package main

import (
	"context"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/godbus/dbus/v5"
)

type emittedSignal struct {
	name   string
	values []any
}

func newTestService(t *testing.T, runFn func(context.Context) error) (*service, chan *dbus.Signal, func() []emittedSignal) {
	t.Helper()
	var mu sync.Mutex
	var emitted []emittedSignal

	s := newService(nil)
	s.idle.Stop()
	s.authFn = func(dbus.Sender) *dbus.Error { return nil }
	s.hasOwnerFn = func(string) (bool, error) { return true, nil }
	s.runFn = runFn
	s.emitFn = func(name string, values ...any) error {
		mu.Lock()
		emitted = append(emitted, emittedSignal{name: name, values: values})
		mu.Unlock()
		return nil
	}

	signals := make(chan *dbus.Signal, 16)
	go s.watchClients(signals)
	t.Cleanup(func() {
		close(signals)
		s.mu.Lock()
		done := s.done
		if s.cancel != nil {
			s.cancel()
		}
		s.mu.Unlock()
		if done != nil {
			<-done
		}
		s.idle.Stop()
	})
	return s, signals, func() []emittedSignal {
		mu.Lock()
		defer mu.Unlock()
		out := make([]emittedSignal, len(emitted))
		copy(out, emitted)
		return out
	}
}

func waitDone(t *testing.T, s *service) {
	t.Helper()
	s.mu.Lock()
	done := s.done
	s.mu.Unlock()
	if done == nil {
		return
	}
	select {
	case <-done:
	case <-time.After(3 * time.Second):
		t.Fatal("timed out waiting for update to finish")
	}
}

func TestUpdateClientDisconnectDuringAuthDoesNotStart(t *testing.T) {
	var runs atomic.Int32
	s, _, _ := newTestService(t, func(ctx context.Context) error {
		runs.Add(1)
		return nil
	})
	s.hasOwnerFn = func(string) (bool, error) { return false, nil }

	err := s.Update(":1.42")
	if err == nil || err.Name != busName+".ClientGone" {
		t.Fatalf("Update err = %v, want %s.ClientGone", err, busName)
	}
	if runs.Load() != 0 {
		t.Fatalf("update started %d times for a disconnected caller", runs.Load())
	}
}

func TestUpdateClientDisconnectDuringOwnerCheckDoesNotStart(t *testing.T) {
	var runs atomic.Int32
	s, signals, _ := newTestService(t, func(ctx context.Context) error {
		runs.Add(1)
		return nil
	})
	s.hasOwnerFn = func(name string) (bool, error) {
		signals <- &dbus.Signal{
			Name: "org.freedesktop.DBus.NameOwnerChanged",
			Body: []any{name, name, ""},
		}
		// Wait briefly so watchClients processes the disconnect before hasOwner returns.
		for range 50 {
			s.mu.Lock()
			joined := s.joining[name]
			s.mu.Unlock()
			if !joined {
				break
			}
			time.Sleep(5 * time.Millisecond)
		}
		return true, nil
	}

	err := s.Update(":1.43")
	if err == nil || err.Name != busName+".ClientGone" {
		t.Fatalf("Update err = %v, want %s.ClientGone", err, busName)
	}
	if runs.Load() != 0 {
		t.Fatalf("update started %d times for a caller that vanished mid-check", runs.Load())
	}
}

func TestUpdateCancelsOnlyWhenLastClientLeaves(t *testing.T) {
	started := make(chan struct{})
	s, signals, emitted := newTestService(t, func(ctx context.Context) error {
		close(started)
		<-ctx.Done()
		return ctx.Err()
	})

	if err := s.Update(":1.10"); err != nil {
		t.Fatalf("first Update: %v", err)
	}
	<-started
	if err := s.Update(":1.11"); err != nil {
		t.Fatalf("second Update: %v", err)
	}

	// First client leaves: update must stay alive for the second client.
	signals <- &dbus.Signal{
		Name: "org.freedesktop.DBus.NameOwnerChanged",
		Body: []any{":1.10", ":1.10", ""},
	}
	time.Sleep(50 * time.Millisecond)
	s.mu.Lock()
	stillRunning := s.cancel != nil
	s.mu.Unlock()
	if !stillRunning {
		t.Fatal("update cancelled while a second client was still connected")
	}

	// Second client leaves: update must cancel and emit Finished(false, "cancelled").
	signals <- &dbus.Signal{
		Name: "org.freedesktop.DBus.NameOwnerChanged",
		Body: []any{":1.11", ":1.11", ""},
	}
	waitDone(t, s)

	sigs := emitted()
	if len(sigs) == 0 {
		t.Fatal("expected Finished signal")
	}
	last := sigs[len(sigs)-1]
	if last.name != iface+".Finished" || len(last.values) != 2 || last.values[0] != false || last.values[1] != "cancelled" {
		t.Fatalf("last signal = %+v, want Finished(false, \"cancelled\")", last)
	}
}

func TestCancelMethodAndNotAuthorized(t *testing.T) {
	started := make(chan struct{})
	s, _, emitted := newTestService(t, func(ctx context.Context) error {
		close(started)
		<-ctx.Done()
		return ctx.Err()
	})
	s.authFn = func(sender dbus.Sender) *dbus.Error {
		if sender == ":1.bad" {
			return dbus.NewError(busName+".NotAuthorized", []any{"denied"})
		}
		return nil
	}

	if err := s.Update(":1.bad"); err == nil || err.Name != busName+".NotAuthorized" {
		t.Fatalf("unauthorized Update = %v", err)
	}
	if err := s.Update(":1.ok"); err != nil {
		t.Fatalf("authorized Update = %v", err)
	}
	<-started
	if err := s.Cancel(":1.bad"); err == nil || err.Name != busName+".NotAuthorized" {
		t.Fatalf("unauthorized Cancel = %v", err)
	}
	if err := s.Cancel(":1.ok"); err != nil {
		t.Fatalf("authorized Cancel = %v", err)
	}
	waitDone(t, s)

	sigs := emitted()
	last := sigs[len(sigs)-1]
	if last.name != iface+".Finished" || last.values[0] != false || last.values[1] != "cancelled" {
		t.Fatalf("last signal = %+v, want Finished(false, \"cancelled\")", last)
	}
}
