package update

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/godbus/dbus/v5"
)

func TestOwnerLost(t *testing.T) {
	lost := &dbus.Signal{
		Name: "org.freedesktop.DBus.NameOwnerChanged",
		Body: []any{busName, ":1.5", ""},
	}
	if !ownerLost(lost) {
		t.Error("expected ownerLost for empty newOwner")
	}
	claimed := &dbus.Signal{
		Name: "org.freedesktop.DBus.NameOwnerChanged",
		Body: []any{busName, "", ":1.6"},
	}
	if ownerLost(claimed) {
		t.Error("ownerLost matched name acquisition")
	}
	other := &dbus.Signal{
		Name: "org.freedesktop.DBus.NameOwnerChanged",
		Body: []any{"org.example.Other", ":1.5", ""},
	}
	if ownerLost(other) {
		t.Error("ownerLost matched another bus name")
	}
}

func TestWaitJobStopsWhenSysupdatedDies(t *testing.T) {
	job := dbus.ObjectPath("/org/freedesktop/sysupdate1/job/_1")
	s := &Sysupdate{signals: make(chan *dbus.Signal, 4)}
	// A stale NameOwnerChanged from before the job started must be ignored.
	s.signals <- &dbus.Signal{
		Name:     "org.freedesktop.DBus.NameOwnerChanged",
		Sequence: 4,
		Body:     []any{busName, ":1.1", ""},
	}
	s.signals <- &dbus.Signal{
		Name:     "org.freedesktop.DBus.NameOwnerChanged",
		Sequence: 10,
		Body:     []any{busName, ":1.2", ""},
	}

	ok, err := s.waitJob(context.Background(), "Acquire", job, 5, "", func() error { return nil })
	if ok || err == nil || !strings.Contains(err.Error(), "systemd-sysupdated stopped") {
		t.Fatalf("waitJob = %v, %v; want systemd-sysupdated stopped error", ok, err)
	}
}

func TestWaitJobCancelThenSysupdatedDies(t *testing.T) {
	job := dbus.ObjectPath("/org/freedesktop/sysupdate1/job/_2")
	s := &Sysupdate{signals: make(chan *dbus.Signal, 2)}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()

	cancelled := false
	go func() {
		s.signals <- &dbus.Signal{
			Name:     "org.freedesktop.DBus.NameOwnerChanged",
			Sequence: 12,
			Body:     []any{busName, ":1.2", ""},
		}
	}()

	ok, err := s.waitJob(ctx, "Install", job, 5, "", func() error {
		cancelled = true
		return errors.New("service gone")
	})
	if ok || !errors.Is(err, context.Canceled) {
		t.Fatalf("waitJob = %v, %v; want context.Canceled", ok, err)
	}
	if !cancelled {
		t.Error("expected cancelJob to be called")
	}
}
