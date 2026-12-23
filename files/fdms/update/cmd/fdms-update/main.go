// fdms-update: update freedesktop-dms (what DMS's updater runs, through its
// systemd-sysupdate backend: patches/zirconium/). It asks fdms-updated, the
// system service that does the work as root, to update, and prints its
// progress lines; Ctrl-C cancels. Like updatectl update, it needs no password
// in an active local session (polkit: org.freedesktop-dms.update). It takes
// no arguments: for other operations, use updatectl.
package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/signal"
	"syscall"

	"github.com/godbus/dbus/v5"
)

const (
	busName = "org.freedesktop_dms.Update1"
	objPath = dbus.ObjectPath("/org/freedesktop_dms/Update1")
	iface   = busName
)

func main() {
	os.Exit(run())
}

func run() int {
	if len(os.Args) > 1 {
		fmt.Fprintln(os.Stderr, "usage: fdms-update (no arguments; see updatectl for more)")
		return 2
	}
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	defer conn.Close()

	// Subscribed before the update starts, so no line is missed.
	for _, match := range [][]dbus.MatchOption{
		{dbus.WithMatchSender(busName), dbus.WithMatchObjectPath(objPath), dbus.WithMatchInterface(iface)},
		{dbus.WithMatchSender("org.freedesktop.DBus"), dbus.WithMatchMember("NameOwnerChanged"), dbus.WithMatchArg(0, busName)},
	} {
		if err := conn.AddMatchSignal(match...); err != nil {
			fmt.Fprintln(os.Stderr, err)
			return 1
		}
	}
	signals := make(chan *dbus.Signal, 256)
	conn.Signal(signals)

	service := conn.Object(busName, objPath)
	var run uint64
	call := service.Call(iface+".Update", dbus.FlagAllowInteractiveAuthorization)
	if err := call.Store(&run); err != nil {
		var dbusErr dbus.Error
		if errors.As(err, &dbusErr) && dbusErr.Name == busName+".NotAuthorized" {
			fmt.Fprintln(os.Stderr, "Not authorized to update the system; try sudo fdms-update")
		} else {
			fmt.Fprintf(os.Stderr, "Could not start the update: %v\n", err)
		}
		return 1
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM, syscall.SIGHUP)
	defer stop()
	interrupted := ctx.Done()
	for {
		select {
		case <-interrupted:
			interrupted = nil // cancel once, then wait for the update to end
			fmt.Println("Cancelling…")
			if err := service.Call(iface+".Cancel", 0).Err; err != nil {
				fmt.Fprintf(os.Stderr, "Could not cancel: %v\n", err)
				return 1
			}
		case sig, ok := <-signals:
			if !ok {
				fmt.Fprintln(os.Stderr, "Lost the connection to the system bus")
				return 1
			}
			switch sig.Name {
			case iface + ".Line":
				if len(sig.Body) == 2 && sig.Body[0] == run {
					fmt.Println(sig.Body[1])
				}
			case iface + ".Finished":
				if len(sig.Body) != 3 || sig.Body[0] != run {
					continue // another update's
				}
				ok, _ := sig.Body[1].(bool)
				message, _ := sig.Body[2].(string)
				switch {
				case ok:
					return 0
				case message == "cancelled":
					fmt.Println("Cancelled.")
					return 130
				default:
					fmt.Fprintf(os.Stderr, "Update failed: %s\n", message)
					return 1
				}
			case "org.freedesktop.DBus.NameOwnerChanged":
				// Before Update's reply, an earlier fdms-updated's.
				if sig.Sequence > call.ResponseSequence && len(sig.Body) == 3 && sig.Body[2] == "" {
					fmt.Fprintln(os.Stderr, "fdms-updated stopped before the update finished")
					return 1
				}
			}
		}
	}
}
