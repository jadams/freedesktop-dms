// fdms-update: update freedesktop-dms (what DMS's updater runs, through its
// systemd-sysupdate backend: patches/zirconium/).
//
//  1. Rebuild the new /usr image from the installed one plus the chunks that
//     changed, and point systemd-sysupdate at it (delta.go).
//  2. Acquire and install the update through systemd-sysupdated's D-Bus API,
//     as updatectl update does (sysupdate.go). Without a rebuilt image (no
//     delta published, or it failed) sysupdate downloads the full image.
//  3. Remove the pointer, and once the update is installed, the rebuilt image.
//
// It prints one line per step and every 10% of a download, for DMS's update
// log. It runs as root through pkexec; like updatectl update, it needs no
// password in an active local session (org.freedesktop-dms.update). It takes
// no arguments: for other operations, use updatectl.
package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"
)

const self = "/usr/bin/fdms-update"

func say(format string, args ...any) {
	fmt.Printf(format+"\n", args...)
}

func main() {
	os.Exit(run())
}

func run() int {
	if len(os.Args) > 1 {
		fmt.Fprintln(os.Stderr, "usage: fdms-update (no arguments; see updatectl for more)")
		return 2
	}
	if os.Getuid() != 0 {
		err := syscall.Exec("/usr/bin/pkexec", []string{"pkexec", self}, os.Environ())
		fmt.Fprintf(os.Stderr, "pkexec: %v\n", err)
		return 1
	}

	lock, err := os.OpenFile("/run/fdms-update.lock", os.O_CREATE|os.O_WRONLY, 0o600)
	if err == nil {
		err = syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "fdms-update is already running")
		return 1
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM, syscall.SIGHUP)
	defer stop()

	delta := NewDelta()
	delta.Clean(false) // a pointer left by an interrupted run
	err = update(ctx, delta)
	delta.Clean(err == nil)
	switch {
	case err == nil:
		return 0
	case ctx.Err() != nil:
		say("Cancelled.")
		return 130
	default:
		fmt.Fprintf(os.Stderr, "Update failed: %v\n", err)
		return 1
	}
}

func update(ctx context.Context, delta *Delta) error {
	sysupdate, err := NewSysupdate()
	if err != nil {
		return err
	}
	defer sysupdate.Close()

	version, err := sysupdate.CheckNew(ctx)
	if err != nil {
		return err
	}
	if version == "" {
		say("The system is up to date.")
		return nil
	}
	say("Update available: %s", version)

	say("Looking for a delta download of the update…")
	if err := delta.Prepare(ctx); err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		say("No delta download this time (%v); downloading the full image.", err)
	}

	acquired, err := sysupdate.Run(ctx, "Acquire", version, "Downloading "+version)
	if err != nil {
		return err
	}
	if !acquired {
		say("%s is already downloaded.", version)
	}
	say("Installing %s…", version)
	if _, err := sysupdate.Run(ctx, "Install", version, ""); err != nil {
		return err
	}
	say("Installed %s; restart to use it.", version)
	return nil
}
