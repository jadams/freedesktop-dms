package update

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"syscall"

	"github.com/godbus/dbus/v5"
)

const (
	busName      = "org.freedesktop.sysupdate1"
	managerPath  = dbus.ObjectPath("/org/freedesktop/sysupdate1")
	hostPath     = dbus.ObjectPath("/org/freedesktop/sysupdate1/target/host")
	targetIface  = busName + ".Target"
	jobIface     = busName + ".Job"
	managerIface = busName + ".Manager"
	noCandidate  = busName + ".NoCandidate"
)

// Sysupdate is a client of systemd-sysupdated, for the host target.
type Sysupdate struct {
	conn    *dbus.Conn
	signals chan *dbus.Signal
}

func NewSysupdate() (*Sysupdate, error) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return nil, err
	}
	s := &Sysupdate{conn: conn, signals: make(chan *dbus.Signal, 256)}
	// Subscribed before any job starts, so none of its signals is missed.
	for _, match := range [][]dbus.MatchOption{
		{dbus.WithMatchSender(busName), dbus.WithMatchObjectPath(managerPath),
			dbus.WithMatchInterface(managerIface), dbus.WithMatchMember("JobRemoved")},
		{dbus.WithMatchSender(busName), dbus.WithMatchInterface("org.freedesktop.DBus.Properties"),
			dbus.WithMatchMember("PropertiesChanged"), dbus.WithMatchArg(0, jobIface)},
		{dbus.WithMatchSender("org.freedesktop.DBus"), dbus.WithMatchInterface("org.freedesktop.DBus"),
			dbus.WithMatchMember("NameOwnerChanged"), dbus.WithMatchArg(0, busName)},
	} {
		if err := conn.AddMatchSignal(match...); err != nil {
			conn.Close()
			return nil, err
		}
	}
	conn.Signal(s.signals)
	return s, nil
}

func (s *Sysupdate) Close() { s.conn.Close() }

// CheckNew returns the version an update would install, "" if none.
func (s *Sysupdate) CheckNew(ctx context.Context) (string, error) {
	var version string
	err := s.conn.Object(busName, hostPath).CallWithContext(ctx, targetIface+".CheckNew", 0).Store(&version)
	return version, err
}

// Run starts a job (Acquire, Install) for version and waits for it. It
// returns false when there was no work to do (Acquire: already downloaded).
// With a label, it prints the job's progress every 10%. When ctx ends, the
// job is cancelled.
func (s *Sysupdate) Run(ctx context.Context, method, version, label string) (bool, error) {
	var (
		gotVersion string
		id         uint64
		job        dbus.ObjectPath
	)
	call := s.conn.Object(busName, hostPath).CallWithContext(ctx, targetIface+"."+method, 0, version, uint64(0))
	err := call.Store(&gotVersion, &id, &job)
	var dbusErr dbus.Error
	if errors.As(err, &dbusErr) && dbusErr.Name == noCandidate {
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("%s: %w", method, err)
	}
	return s.waitJob(ctx, method, job, call.ResponseSequence, label, func() error {
		return s.conn.Object(busName, job).Call(jobIface+".Cancel", 0).Err
	})
}

func (s *Sysupdate) waitJob(ctx context.Context, method string, job dbus.ObjectPath, minSeq dbus.Sequence, label string, cancelJob func() error) (bool, error) {
	progress := newProgress(label)
	done := ctx.Done()
	for {
		select {
		case <-done:
			done = nil // cancel once, then wait for the job to end
			say("Cancelling…")
			if err := cancelJob(); err != nil {
				say("Could not cancel: %v", err)
			}
		case sig, ok := <-s.signals:
			if !ok {
				return false, errors.New("lost the connection to systemd-sysupdated")
			}
			if sig.Sequence >= minSeq && ownerLost(sig) {
				if ctx.Err() != nil {
					return false, ctx.Err()
				}
				return false, fmt.Errorf("systemd-sysupdated stopped before %s finished", method)
			}
			if status, removed := jobRemoved(sig, job); removed {
				if ctx.Err() != nil {
					return false, ctx.Err()
				}
				if status != 0 {
					return false, fmt.Errorf("%s failed: %s", method, describeStatus(status))
				}
				progress.finish()
				return true, nil
			}
			if percent, changed := jobProgress(sig, job); changed {
				progress.set(int(percent))
			}
		}
	}
}

func ownerLost(sig *dbus.Signal) bool {
	if sig.Name != "org.freedesktop.DBus.NameOwnerChanged" || len(sig.Body) != 3 {
		return false
	}
	name, ok1 := sig.Body[0].(string)
	newOwner, ok2 := sig.Body[2].(string)
	return ok1 && ok2 && name == busName && newOwner == ""
}

func jobRemoved(sig *dbus.Signal, job dbus.ObjectPath) (int32, bool) {
	if sig.Name != managerIface+".JobRemoved" || len(sig.Body) != 3 {
		return 0, false
	}
	path, ok1 := sig.Body[1].(dbus.ObjectPath)
	status, ok2 := sig.Body[2].(int32)
	return status, ok1 && ok2 && path == job
}

func jobProgress(sig *dbus.Signal, job dbus.ObjectPath) (uint32, bool) {
	if sig.Path != job || sig.Name != "org.freedesktop.DBus.Properties.PropertiesChanged" || len(sig.Body) < 2 {
		return 0, false
	}
	changed, ok := sig.Body[1].(map[string]dbus.Variant)
	if !ok {
		return 0, false
	}
	v, ok := changed["Progress"]
	if !ok {
		return 0, false
	}
	percent, ok := v.Value().(uint32)
	return percent, ok
}

// A job's exit: 0, a positive exit status or a negative errno.
func describeStatus(status int32) string {
	if status < 0 {
		return syscall.Errno(-status).Error()
	}
	return fmt.Sprintf("exit status %d", status)
}

// progress prints "<label>: N%" every 10%, from 10%. The rebuild reports from
// several goroutines, hence the lock.
type progress struct {
	mu       sync.Mutex
	label    string
	reported int
}

func newProgress(label string) *progress { return &progress{label: label} }

func (p *progress) set(percent int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	step := min(percent, 100) / 10 * 10
	if p.label == "" || step <= p.reported {
		return
	}
	p.reported = step
	say("%s: %d%%", p.label, step)
}

func (p *progress) finish() { p.set(100) }
