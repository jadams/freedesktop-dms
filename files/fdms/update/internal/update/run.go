// Package update updates freedesktop-dms, as root (fdms-updated):
//
//  1. Rebuild the update's files from the installed ones plus the chunks
//     that changed, and point systemd-sysupdate at them (delta.go).
//  2. Acquire and install the update through systemd-sysupdated's D-Bus API,
//     as updatectl update does (sysupdate.go). A file without a rebuilt copy
//     (no delta published, or it failed) is downloaded whole; if sysupdate
//     fails with the rebuilt files, they are dropped and the whole update
//     downloaded instead.
//  3. Remove the pointers, and once the update is installed, the rebuilt
//     files.
//
// It reports one line per step and every 10% of a download through Say.
package update

import (
	"context"
	"fmt"
	"sync"
)

var (
	sayMu  sync.Mutex
	sayOut = func(line string) { fmt.Println(line) }
)

// SetOutput sends the progress lines to out instead of stdout.
func SetOutput(out func(line string)) {
	sayMu.Lock()
	defer sayMu.Unlock()
	sayOut = out
}

func say(format string, args ...any) {
	line := fmt.Sprintf(format, args...)
	sayMu.Lock()
	defer sayMu.Unlock()
	sayOut(line)
}

// Run updates the system. When ctx ends, the sysupdate job is cancelled and
// Run returns ctx's error.
func Run(ctx context.Context) error {
	delta := NewDelta()
	delta.Clean(false) // a pointer left by an interrupted run
	err := run(ctx, delta)
	delta.Clean(err == nil)
	if err != nil && ctx.Err() != nil {
		return ctx.Err()
	}
	return err
}

func run(ctx context.Context, delta *Delta) error {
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
	rebuilt := true
	if _, err := delta.Prepare(ctx, version); err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		rebuilt = false
		say("No delta download this time (%v); downloading the full update.", err)
	}

	// From rebuilt files sysupdate only copies local files into place.
	label := "Downloading " + version
	if rebuilt {
		label = "Writing " + version
	}
	acquired, err := sysupdate.Run(ctx, "Acquire", version, label)
	if err != nil && rebuilt && ctx.Err() == nil {
		// e.g. a rebuilt file sysupdate does not accept: the full download
		// still can be.
		say("Acquiring from the rebuilt files failed (%v); downloading the full update.", err)
		delta.Clean(true)
		acquired, err = sysupdate.Run(ctx, "Acquire", version, "Downloading "+version)
	}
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
