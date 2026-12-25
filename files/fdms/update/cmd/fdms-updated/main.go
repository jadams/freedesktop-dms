// fdms-updated: the system service that updates freedesktop-dms, started by
// D-Bus activation (org.freedesktop_dms.Update1). It runs as root, checks
// polkit (org.freedesktop-dms.update) for each caller, and runs one update at
// a time (internal/update), reporting through signals:
//
//	Update() (t run)       start an update, or follow the one running
//	Cancel()               cancel it (root, or the user who started it)
//	Line(t run, s text)    a progress line
//	Finished(t run, b ok, s error)
//
// The signals carry the run's ID because they can overtake Update's reply.
//
// The update is cancelled when every client that asked for it is gone, so
// DMS's Cancel, which kills fdms-update, works. It exits when idle.
package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"os"
	"os/signal"
	"sync"
	"syscall"
	"time"

	"freedesktop-dms/fdms-update/internal/update"

	"github.com/godbus/dbus/v5"
	"github.com/godbus/dbus/v5/introspect"
)

const (
	busName  = "org.freedesktop_dms.Update1"
	objPath  = dbus.ObjectPath("/org/freedesktop_dms/Update1")
	iface    = busName
	actionID = "org.freedesktop-dms.update"
	idleExit = 2 * time.Minute
)

const introspection = `
<node>
  <interface name="` + iface + `">
    <method name="Update"><arg name="run" type="t" direction="out"/></method>
    <method name="Cancel"/>
    <signal name="Line"><arg name="run" type="t"/><arg name="text" type="s"/></signal>
    <signal name="Finished"><arg name="run" type="t"/><arg name="ok" type="b"/><arg name="error" type="s"/></signal>
  </interface>` + introspect.IntrospectDataString + `</node>`

type service struct {
	conn *dbus.Conn

	// hooks replaced in unit tests; nil uses the system bus / update.Run
	uidFn      func(dbus.Sender) (uint32, *dbus.Error)
	authFn     func(dbus.Sender) *dbus.Error
	hasOwnerFn func(string) (bool, error)
	runFn      func(context.Context) error
	emitFn     func(string, ...any) error

	mu      sync.Mutex
	cancel  context.CancelFunc // set while an update runs
	done    chan struct{}
	runID   uint64
	owner   uint32          // the user who started the running update
	clients map[string]bool // unique bus names following the update
	joining map[string]bool // callers past auth, checking bus ownership
	pending int             // calls being authorized or checked (a password prompt can take long)
	idle    *time.Timer
}

func newService(conn *dbus.Conn) *service {
	s := &service{
		conn:    conn,
		clients: map[string]bool{},
		joining: map[string]bool{},
	}
	s.idle = time.AfterFunc(idleExit, s.exitIfIdle)
	return s
}

func main() {
	log.SetFlags(0)
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		log.Fatal(err)
	}
	s := newService(conn)

	if err := conn.Export(s, objPath, iface); err != nil {
		log.Fatal(err)
	}
	if err := conn.Export(introspect.Introspectable(introspection), objPath, "org.freedesktop.DBus.Introspectable"); err != nil {
		log.Fatal(err)
	}
	// Clients that go away (fdms-update killed, DMS's Cancel).
	if err := conn.AddMatchSignal(dbus.WithMatchSender("org.freedesktop.DBus"),
		dbus.WithMatchInterface("org.freedesktop.DBus"), dbus.WithMatchMember("NameOwnerChanged")); err != nil {
		log.Fatal(err)
	}
	signals := make(chan *dbus.Signal, 64)
	conn.Signal(signals)
	go s.watchClients(signals)

	reply, err := conn.RequestName(busName, dbus.NameFlagDoNotQueue)
	if err != nil {
		log.Fatal(err)
	}
	if reply != dbus.RequestNameReplyPrimaryOwner {
		log.Fatalf("%s is already taken", busName)
	}

	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGTERM, syscall.SIGINT)
	<-stop
	s.mu.Lock()
	done := s.done
	if s.cancel != nil {
		s.cancel()
	}
	s.mu.Unlock()
	if done != nil {
		<-done
	}
}

// Update starts an update, or adds the caller to the one running. It returns
// the run's ID.
func (s *service) Update(sender dbus.Sender) (uint64, *dbus.Error) {
	uid, authErr := s.authorizeCall(sender)
	if authErr != nil {
		return 0, authErr
	}
	name := string(sender)
	// Record the caller in joining before checking NameHasOwner: if the
	// client disconnected during authorizeCall, hasOwner returns false; if it
	// disconnects after hasOwner, watchClients clears joining[name].
	s.mu.Lock()
	s.pending++
	s.idle.Stop()
	s.joining[name] = true
	s.mu.Unlock()

	alive, err := s.hasOwner(name)

	s.mu.Lock()
	defer s.mu.Unlock()
	s.pending--
	stillJoined := s.joining[name]
	delete(s.joining, name)
	if err != nil || !alive || !stillJoined {
		if s.pending == 0 && s.cancel == nil {
			s.idle.Reset(idleExit)
		}
		if err != nil {
			return 0, dbus.MakeFailedError(err)
		}
		return 0, dbus.NewError(busName+".ClientGone", []any{"caller disconnected before the update started"})
	}
	s.clients[name] = true
	if s.cancel != nil {
		return s.runID, nil
	}
	ctx, cancel := context.WithCancel(context.Background())
	s.cancel, s.done = cancel, make(chan struct{})
	id := uint64(time.Now().UnixNano()) // unique across restarts too
	if id <= s.runID {
		id = s.runID + 1
	}
	s.runID, s.owner = id, uid
	s.idle.Stop()
	go s.run(ctx, s.runID, s.done)
	return s.runID, nil
}

func (s *service) hasOwner(name string) (bool, error) {
	if s.hasOwnerFn != nil {
		return s.hasOwnerFn(name)
	}
	var owned bool
	err := s.conn.BusObject().Call("org.freedesktop.DBus.NameHasOwner", 0, name).Store(&owned)
	return owned, err
}

func (s *service) emit(signal string, values ...any) {
	if s.emitFn != nil {
		_ = s.emitFn(signal, values...)
		return
	}
	_ = s.conn.Emit(objPath, signal, values...)
}

// Cancel cancels the running update, for root and the user who started it.
// Others who follow it can only leave.
func (s *service) Cancel(sender dbus.Sender) *dbus.Error {
	uid, err := s.callerUID(sender)
	if err != nil {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.cancel == nil {
		return nil
	}
	if uid != 0 && uid != s.owner {
		return dbus.NewError(busName+".NotAuthorized", []any{"another user started this update"})
	}
	s.cancel()
	return nil
}

func (s *service) run(ctx context.Context, id uint64, done chan struct{}) {
	update.SetOutput(func(line string) {
		fmt.Println(line) // the journal
		s.emit(iface+".Line", id, line)
	})
	runFn := s.runFn
	if runFn == nil {
		runFn = update.Run
	}
	err := runFn(ctx)
	message := ""
	switch {
	case errors.Is(err, context.Canceled):
		message = "cancelled"
	case err != nil:
		message = err.Error()
	}
	if err != nil {
		fmt.Println("Update failed:", message)
	}

	s.mu.Lock()
	s.emit(iface+".Finished", id, err == nil, message)
	s.cancel, s.done = nil, nil
	s.clients = map[string]bool{}
	s.idle.Reset(idleExit)
	s.mu.Unlock()
	close(done)
}

func (s *service) watchClients(signals chan *dbus.Signal) {
	for sig := range signals {
		if sig.Name != "org.freedesktop.DBus.NameOwnerChanged" || len(sig.Body) != 3 {
			continue
		}
		name, _ := sig.Body[0].(string)
		newOwner, _ := sig.Body[2].(string)
		if newOwner != "" {
			continue
		}
		s.mu.Lock()
		delete(s.joining, name)
		if s.clients[name] {
			delete(s.clients, name)
			if len(s.clients) == 0 && s.cancel != nil {
				fmt.Println("Every client is gone; cancelling the update.")
				s.cancel()
			}
		}
		s.mu.Unlock()
	}
}

func (s *service) exitIfIdle() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.cancel == nil && s.pending == 0 {
		s.conn.Close()
		os.Exit(0)
	}
}

// authorizeCall is authorize, keeping the service from exiting while it
// waits (for a password, perhaps longer than idleExit).
func (s *service) authorizeCall(sender dbus.Sender) (uint32, *dbus.Error) {
	s.mu.Lock()
	s.pending++
	s.idle.Stop()
	s.mu.Unlock()
	uid, err := s.authorize(sender)
	s.mu.Lock()
	s.pending--
	if s.pending == 0 && s.cancel == nil {
		s.idle.Reset(idleExit)
	}
	s.mu.Unlock()
	return uid, err
}

func (s *service) callerUID(sender dbus.Sender) (uint32, *dbus.Error) {
	if s.uidFn != nil {
		return s.uidFn(sender)
	}
	var uid uint32
	if err := s.conn.BusObject().Call("org.freedesktop.DBus.GetConnectionUnixUser", 0, string(sender)).Store(&uid); err != nil {
		return 0, dbus.MakeFailedError(err)
	}
	return uid, nil
}

// authorize lets root through and asks polkit about everyone else, with
// interactive authentication (a password prompt where an agent runs). It returns the caller's uid.
func (s *service) authorize(sender dbus.Sender) (uint32, *dbus.Error) {
	uid, uidErr := s.callerUID(sender)
	if uidErr != nil || uid == 0 {
		return uid, uidErr
	}
	if s.authFn != nil {
		return uid, s.authFn(sender)
	}
	subject := struct {
		Kind    string
		Details map[string]dbus.Variant
	}{"system-bus-name", map[string]dbus.Variant{"name": dbus.MakeVariant(string(sender))}}
	// The reply is one struct, (bba{ss}): authorized, challenge, details.
	var result struct {
		Authorized, Challenge bool
		Details               map[string]string
	}
	err := s.conn.Object("org.freedesktop.PolicyKit1", "/org/freedesktop/PolicyKit1/Authority").
		Call("org.freedesktop.PolicyKit1.Authority.CheckAuthorization", 0,
			subject, actionID, map[string]string{}, uint32(1), "").
		Store(&result)
	if err != nil {
		return uid, dbus.MakeFailedError(err)
	}
	if !result.Authorized {
		return uid, dbus.NewError(busName+".NotAuthorized", []any{"not authorized to update the system"})
	}
	return uid, nil
}
