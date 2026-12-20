#!/usr/bin/env python3
"""Unit tests for the installer account validation helpers in patch 0006."""

import ast
import grp
import pathlib
import pwd
import re
import types
import unicodedata
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
PATCH_0006 = ROOT / "patches/gnome-build-meta/0006-Installer-create-the-user-account-and-install-extens.patch"
PATCH_0017 = ROOT / "patches/gnome-build-meta/0017-Installer-Asahi-free-space-mode-and-passphrase-LUKS2.patch"


def extract_installer_py_additions(patch_text):
    """Return the Python code lines added to installer.py by patch 0006."""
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
    text = PATCH_0006.read_text()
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
    return ns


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


class PassphraseValidationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not PATCH_0017.exists():
            raise unittest.SkipTest("patch 0017 not present on this branch")
        added = extract_installer_py_additions(PATCH_0017.read_text())
        start = added.index("def disk_passphrase_error(")
        end = added.index("\n\n", start)
        ns = {"_": lambda s: s}
        exec(compile(ast.parse(added[start:end]), "<patch-0017-passphrase>", "exec"), ns)
        cls.disk_passphrase_error = staticmethod(ns["disk_passphrase_error"])

    def test_disabled_ignores_passphrase(self):
        self.assertIsNone(self.disk_passphrase_error(False, "", "mismatch"))
        self.assertIsNone(self.disk_passphrase_error(False, "a\0b", "a\0b"))

    def test_valid_passphrase(self):
        self.assertIsNone(self.disk_passphrase_error(True, "correct horse battery staple", "correct horse battery staple"))
        self.assertIsNone(self.disk_passphrase_error(True, "p@ss! 123", None))

    def test_mismatch_and_null_byte(self):
        self.assertIsNotNone(self.disk_passphrase_error(True, "secret1", "secret2"))
        self.assertIsNotNone(self.disk_passphrase_error(True, "sec\0ret", "sec\0ret"))


if __name__ == "__main__":
    unittest.main()
