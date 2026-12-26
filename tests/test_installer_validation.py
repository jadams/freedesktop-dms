#!/usr/bin/env python3
"""Unit tests for the installer account validation helpers in the installer patch."""

import ast
import grp
import pathlib
import pwd
import re
import textwrap
import types
import unicodedata
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
(INSTALLER_PATCH,) = (ROOT / "patches/gnome-build-meta").glob("*-Installer-create-the-user-account-*.patch")


def extract_installer_py_additions(patch_text):
    """Return the Python code lines added to installer.py by the installer patch."""
    in_installer = False
    added = []
    for line in patch_text.splitlines():
        if line.startswith("diff --git "):
            in_installer = line.endswith("b/files/gnomeos/live/proto-installer/installer.py")
            continue
        if not in_installer:
            continue
        if line.startswith("+++") or line.startswith("@@"):
            continue
        if line.startswith("+"):
            added.append(line[1:])
    return "\n".join(added)


def load_installer_helpers():
    text = INSTALLER_PATCH.read_text()
    # Extract the self-contained helper block between USERNAME_RE and @Gtk.Template
    # plus AccountPage._error from the added lines of installer.py.
    added = extract_installer_py_additions(text)
    start = added.index("USERNAME_RE = ")
    end = added.index("@Gtk.Template(resource_path=\"/org/gnome/os/proto-installer/account-page.ui\")")
    helpers_src = added[start:end]

    ns = {
        "re": re,
        "unicodedata": unicodedata,
        "pwd": pwd,
        "grp": grp,
        "_": lambda s: s,
    }
    exec(compile(ast.parse(helpers_src), "<patch-0006-helpers>", "exec"), ns)

    # Also extract AccountPage._error to test the exact method wired to the UI.
    cls_start = added.index("class AccountPage(")
    cls_end = added.index("    def _validate(", cls_start)
    err_start = added.index("    def _error(", cls_start, cls_end)
    err_src = "\n".join(line[4:] for line in added[err_start:cls_end].splitlines())
    exec(compile(ast.parse(err_src), "<patch-0006-error>", "exec"), ns)

    # And InstallerApp.start_install, which both install paths use.
    start = added.index("    def start_install(")
    end = added.index("            self._on_error(error)\n", start) + len("            self._on_error(error)\n")
    ns["dbus"] = types.SimpleNamespace(exceptions=types.SimpleNamespace(DBusException=FakeDBusException))
    exec(compile(ast.parse(textwrap.dedent(added[start:end])), "<patch-0006-install>", "exec"), ns)
    return ns


class FakeDBusException(Exception):
    def __init__(self, message, dbus_message=None):
        super().__init__(message)
        self._dbus_message = message if dbus_message is None else dbus_message

    def get_dbus_message(self):
        return self._dbus_message


class FakeEntry:
    def __init__(self, text):
        self._text = text

    def get_text(self):
        return self._text


class InstallerValidationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ns = load_installer_helpers()

    def check_page_error(self, full_name, username, password, confirm):
        page = types.SimpleNamespace(
            FullName=FakeEntry(full_name),
            Username=FakeEntry(username),
            Password=FakeEntry(password),
            Confirm=FakeEntry(confirm),
        )
        return self.ns["_error"](page)

    def test_username_from_full_name(self):
        fn = self.ns["username_from_full_name"]
        self.assertEqual(fn("Ada Lovelace"), "ada")
        self.assertEqual(fn("  Élodie Martin "), "elodie")
        self.assertEqual(fn("42test"), "_42test")
        self.assertEqual(fn("   "), "")
        self.assertEqual(len(fn("a" * 50)), 32)

    def test_valid_account(self):
        self.assertIsNone(self.check_page_error("Alice Example", "alice_fdms_test", "secret", "secret"))

    def test_invalid_usernames(self):
        for bad in ("Alice", "1alice", "-alice", "a b", "a" * 33, "live", "root", "greeter"):
            with self.subTest(username=bad):
                self.assertIsNotNone(self.check_page_error("Alice", bad, "secret", "secret"))

    def test_invalid_full_name_and_mismatch(self):
        self.assertIsNotNone(self.check_page_error("Alice:Admin", "alice_fdms_test", "secret", "secret"))
        self.assertIsNotNone(self.check_page_error("Alice", "alice_fdms_test", "secret", "other"))

    def test_system_entries_and_line_breaks_when_supported(self):
        if "account_error" not in self.ns:
            self.skipTest("account_error added by #45 / PR #65")
        existing_user = next(u.pw_name for u in pwd.getpwall() if u.pw_name not in self.ns["RESERVED_USERNAMES"])
        existing_group = next(g.gr_name for g in grp.getgrall() if g.gr_name not in self.ns["RESERVED_USERNAMES"])
        self.assertIsNotNone(self.check_page_error("Alice", existing_user, "secret", "secret"))
        self.assertIsNotNone(self.check_page_error("Alice", existing_group, "secret", "secret"))
        self.assertIsNotNone(self.check_page_error("Alice", "alice_fdms_test", "sec\nret", "sec\nret"))
        self.assertIsNotNone(self.check_page_error("Alice", "alice_fdms_test", "sec\rret", "sec\rret"))
        self.assertIsNotNone(self.check_page_error("Ali\nce", "alice_fdms_test", "secret", "secret"))

    def start_install(self, empty, account, oem=False, format_error=None, install_error=None):
        """Run InstallerApp.start_install; return what it did, in order."""
        did = []

        def step(name, error, result=None):
            def call(*_args, **_kwargs):
                did.append(name)
                if error:
                    if isinstance(error, Exception):
                        raise error
                    raise FakeDBusException(error)
                return result
            return call

        row = types.SimpleNamespace(
            is_empty=lambda: empty,
            get_device_name=lambda: "vda",
            get_block=lambda: types.SimpleNamespace(Format=step("format", format_error)),
        )
        app = types.SimpleNamespace(
            account=account,
            installer=types.SimpleNamespace(install=step("install", install_error, "key")),
            display_recovery=lambda key: did.append(("status", key)),
            _on_error=lambda message: did.append(("error", message)),
        )
        self.ns["start_install"](app, row, oem)
        return did

    def test_start_install(self):
        good = ("Alice", "alice_fdms_test", "secret", "", "", "")
        self.assertEqual(self.start_install(True, good), ["install", ("status", "key")])
        self.assertEqual(self.start_install(False, good), ["format", "install", ("status", "key")])
        self.assertEqual(self.start_install(True, None, oem=True), ["install", ("status", "key")])

    def test_start_install_rejects_bad_accounts_before_touching_the_disk(self):
        for empty in (True, False):
            for bad in (("Alice", "root", "secret"), ("Alice", "", "secret"), ("Alice", "alice_fdms_test", "")):
                with self.subTest(empty=empty, account=bad):
                    did = self.start_install(empty, bad)
                    self.assertEqual([d[0] for d in did], ["status", "error"])

    def test_start_install_shows_dbus_errors(self):
        good = ("Alice", "alice_fdms_test", "secret", "", "", "")
        self.assertEqual(self.start_install(True, good, install_error="denied"),
                         ["install", ("status", ""), ("error", "denied")])
        self.assertEqual(self.start_install(False, good, format_error="busy"),
                         ["format", ("status", ""), ("error", "busy")])
        # DBusException.get_dbus_message() can be None or empty; fall back to str(e).
        no_msg = FakeDBusException("org.freedesktop.DBus.Error.NoReply", dbus_message="")
        no_msg.get_dbus_message = lambda: None
        self.assertEqual(self.start_install(True, good, install_error=no_msg),
                         ["install", ("status", ""), ("error", "org.freedesktop.DBus.Error.NoReply")])


if __name__ == "__main__":
    unittest.main()
