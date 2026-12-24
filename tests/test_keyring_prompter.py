#!/usr/bin/env python3
"""Unit tests for files/fdms/session/fdms-keyring-prompter protocol handling."""

import importlib.machinery
import importlib.util
import pathlib
import sys
import types
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
PROMPTER_PATH = ROOT / "files/fdms/session/fdms-keyring-prompter"


class FakeVariant:
    def __init__(self, sig, value):
        # like the real one, for the types the prompter checks
        if not isinstance(value, {"s": str, "i": int}.get(sig, object)):
            raise TypeError(f"{value!r} is not a {sig}")
        self.sig = sig
        self.value = value

    def unpack(self):
        return self.value


class FakeExchange:
    def __init__(self):
        self.valid = True
        self.received_payloads = []
        self.sent_passwords = []

    @classmethod
    def new(cls, _protocol):
        return cls()

    def begin(self):
        return "BEGIN_TOKEN"

    def receive(self, payload):
        self.received_payloads.append(payload)
        return payload != "BAD_EXCHANGE"

    def send(self, password, _length):
        self.sent_passwords.append(password)
        return f"ENC:{password}"


class FakeDialog:
    instances = []

    def __init__(self, props, want_password, on_done):
        self.props = dict(props)
        self.want_password = want_password
        self.on_done = on_done
        self.done = False
        self.closed = False
        FakeDialog.instances.append(self)

    def answer(self, ok, password=None, chosen=None):
        self.done = True
        self.on_done(ok, password, chosen)

    def close(self):
        self.done = True
        self.closed = True


class FakeInvocation:
    def __init__(self):
        self.returned = False
        self.dbus_error = None
        self.gerror = None

    def return_value(self, _val):
        self.returned = True

    def return_dbus_error(self, name, message):
        self.dbus_error = (name, message)

    def return_gerror(self, err):
        self.gerror = err


class FakeConn:
    def __init__(self):
        self.registered = None
        self.calls = []

    def register_object(self, path, iface, on_call, _get, _set):
        self.registered = (path, iface, on_call)

    def call(self, sender, path, iface, method, params, *_rest):
        self.calls.append((sender, path, iface, method, params))


class FakeApp:
    def __init__(self):
        self.quit_called = False

    def quit(self):
        self.quit_called = True


def load_prompter_module():
    """Load fdms-keyring-prompter with minimal gi/GTK stubs."""
    idle_queue = []
    watches = {}
    next_id = [1]
    timers = {}

    def alloc_id():
        val = next_id[0]
        next_id[0] += 1
        return val

    gi_mod = types.ModuleType("gi")
    gi_mod.require_version = lambda *a, **k: None
    repo_mod = types.ModuleType("gi.repository")

    glib_mod = types.SimpleNamespace(
        Variant=FakeVariant,
        Error=type("FakeGLibError", (Exception,), {}),
        SOURCE_REMOVE=False,
        idle_add=lambda fn, *args: (idle_queue.append((fn, args)), alloc_id())[1],
        timeout_add_seconds=lambda _sec, fn: (timers.__setitem__(tid := alloc_id(), fn), tid)[1],
        source_remove=lambda sid: timers.pop(sid, None),
    )

    def watch_name(_conn, sender, _flags, _appeared, vanished):
        wid = alloc_id()
        watches[wid] = (sender, vanished)
        return wid

    def unwatch_name(wid):
        watches.pop(wid, None)

    gio_mod = types.SimpleNamespace(
        DBusNodeInfo=types.SimpleNamespace(
            new_for_xml=lambda _xml: types.SimpleNamespace(interfaces=["iface"])
        ),
        DBusCallFlags=types.SimpleNamespace(NO_AUTO_START=0),
        BusNameWatcherFlags=types.SimpleNamespace(NONE=0),
        ApplicationFlags=types.SimpleNamespace(NON_UNIQUE=0),
        BusType=types.SimpleNamespace(SESSION=0),
        bus_watch_name_on_connection=watch_name,
        bus_unwatch_name=unwatch_name,
    )
    gtk_mod = types.SimpleNamespace(Application=object)
    gdk_mod = types.SimpleNamespace()
    gcr_mod = types.SimpleNamespace(SecretExchange=FakeExchange)

    repo_mod.Gcr = gcr_mod
    repo_mod.Gdk = gdk_mod
    repo_mod.Gio = gio_mod
    repo_mod.GLib = glib_mod
    repo_mod.Gtk = gtk_mod
    gi_mod.repository = repo_mod

    saved = {k: sys.modules.get(k) for k in ("gi", "gi.repository")}
    sys.modules["gi"] = gi_mod
    sys.modules["gi.repository"] = repo_mod
    try:
        loader = importlib.machinery.SourceFileLoader("fdms_keyring_prompter", str(PROMPTER_PATH))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
    finally:
        for k, v in saved.items():
            if v is None:
                sys.modules.pop(k, None)
            else:
                sys.modules[k] = v

    mod.Dialog = FakeDialog
    return mod, idle_queue, watches, timers


class PrompterTest(unittest.TestCase):
    def setUp(self):
        FakeDialog.instances.clear()
        self.mod, self.idle_queue, self.watches, self.timers = load_prompter_module()
        self.app = FakeApp()
        self.conn = FakeConn()
        self.prompter = self.mod.Prompter(self.app)
        self.prompter.register(self.conn)

    def drain_idle(self):
        while self.idle_queue:
            fn, args = self.idle_queue.pop(0)
            fn(*args)

    def invoke(self, sender, method, *args):
        inv = FakeInvocation()
        self.prompter._on_call(
            self.conn, sender, self.mod.OBJECT_PATH,
            "org.gnome.keyring.internal.Prompter", method,
            FakeVariant("()", args), inv,
        )
        self.drain_idle()
        return inv

    def test_password_prompt_flow(self):
        inv = self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.assertTrue(inv.returned)
        self.assertEqual(len(self.conn.calls), 1)
        sender, path, _iface, method, params = self.conn.calls[0]
        self.assertEqual((sender, path, method), (":1.1", "/cb/1", "PromptReady"))
        self.assertEqual(params.value[0], "")
        self.assertEqual(params.value[2], "BEGIN_TOKEN")

        props = {
            "title": FakeVariant("v", FakeVariant("s", "Unlock")),
            "choice-label": FakeVariant("v", FakeVariant("s", "Auto-unlock")),
        }
        inv = self.invoke(":1.1", "PerformPrompt", "/cb/1", "password", props, "CLIENT_EXCHANGE")
        self.assertTrue(inv.returned)
        self.assertEqual(len(FakeDialog.instances), 1)
        dlg = FakeDialog.instances[0]
        self.assertTrue(dlg.want_password)

        dlg.answer(True, password="s3cr3t", chosen=True)
        self.assertEqual(len(self.conn.calls), 2)
        reply, out_props, sent = self.conn.calls[1][4].value
        self.assertEqual(reply, "yes")
        self.assertEqual(sent, "ENC:s3cr3t")
        self.assertEqual(out_props["choice-chosen"].value.value, True)

        inv = self.invoke(":1.1", "StopPrompting", "/cb/1")
        self.assertTrue(inv.returned)
        self.assertEqual(self.conn.calls[-1][3], "PromptDone")
        self.assertIsNone(self.prompter.active)

    def test_cancel_sends_no_without_password(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.invoke(":1.1", "PerformPrompt", "/cb/1", "password", {}, "EX")
        FakeDialog.instances[0].answer(False, password=None, chosen=None)
        reply, _props, sent = self.conn.calls[-1][4].value
        self.assertEqual(reply, "no")
        self.assertEqual(sent, "ENC:None")

    def test_queue_and_vanished_caller(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.invoke(":1.2", "BeginPrompting", "/cb/2")
        self.assertEqual(self.prompter.active.sender, ":1.1")
        self.assertEqual(len(self.conn.calls), 1)

        self.invoke(":1.1", "PerformPrompt", "/cb/1", "confirm", {}, "EX1")
        dlg1 = FakeDialog.instances[0]

        # Caller :1.1 vanishes mid-dialog: close dialog, no PromptDone, advance to :1.2.
        self.prompter._on_vanished(self.conn, ":1.1")
        self.drain_idle()
        self.assertTrue(dlg1.closed)
        self.assertEqual(self.prompter.active.sender, ":1.2")
        self.assertEqual(self.conn.calls[-1][0], ":1.2")
        self.assertEqual(self.conn.calls[-1][3], "PromptReady")
        self.assertFalse(any(c[0] == ":1.1" and c[3] == "PromptDone" for c in self.conn.calls))

    def test_protocol_errors(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        dup = self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.assertIsNotNone(dup.dbus_error)

        wrong_caller = self.invoke(":1.9", "PerformPrompt", "/cb/9", "password", {}, "EX")
        self.assertIsNotNone(wrong_caller.dbus_error)

        bad_kind = self.invoke(":1.1", "PerformPrompt", "/cb/1", "bogus", {}, "EX")
        self.assertIsNotNone(bad_kind.dbus_error)

        bad_ex = self.invoke(":1.1", "PerformPrompt", "/cb/1", "password", {}, "BAD_EXCHANGE")
        self.assertIsNotNone(bad_ex.dbus_error)

    def test_stopping_a_queued_prompt_sends_done(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.invoke(":1.2", "BeginPrompting", "/cb/2")
        self.assertTrue(self.invoke(":1.2", "StopPrompting", "/cb/2").returned)
        self.assertEqual(self.conn.calls[-1][:2] + (self.conn.calls[-1][3],), (":1.2", "/cb/2", "PromptDone"))
        self.assertEqual(self.prompter.active.sender, ":1.1")
        # only the sender with a prompt left is still watched
        self.assertEqual(list(self.prompter.watches), [":1.1"])
        self.assertEqual(len(self.watches), 1)

    def test_wrong_property_type_is_refused_and_recoverable(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        bad = self.invoke(":1.1", "PerformPrompt", "/cb/1", "password", {"title": 5}, "EX")
        self.assertIsNotNone(bad.dbus_error)
        self.assertEqual(FakeDialog.instances, [])
        self.assertEqual(self.prompter.active.props, {})
        good = self.invoke(":1.1", "PerformPrompt", "/cb/1", "password", {"title": "Unlock"}, "EX")
        self.assertTrue(good.returned)
        FakeDialog.instances[0].answer(True, password="x")
        self.assertEqual(self.conn.calls[-1][4].value[0], "yes")

    def test_idle_timeout_waits_for_active_prompt(self):
        self.invoke(":1.1", "BeginPrompting", "/cb/1")
        self.prompter._on_idle()
        self.assertFalse(self.app.quit_called)

        self.invoke(":1.1", "StopPrompting", "/cb/1")
        self.prompter._on_idle()
        self.assertTrue(self.app.quit_called)


if __name__ == "__main__":
    unittest.main()
