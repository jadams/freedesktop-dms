"""Unit tests for the non-downgrading Asahi early-boot stack refresher."""

import os
import pathlib
import stat
import subprocess
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "files" / "fdms" / "asahi" / "asahi-update-m1n1"

FAKE_UPDATE_M1N1 = """#!/bin/sh
set -eu
target="$1"
printf '%s|%s|%s|' "$(cat "$M1N1")" "$(cat "$U_BOOT")" "$(cat "$DTBS"/apple/*.dtb)" > "${target}.new"
if [ -r "${CONFIG:-}" ]; then
    cat "$CONFIG" >> "${target}.new"
fi
if [ -e "$target" ]; then
    h1=$(sha512sum "$target" | cut -d' ' -f1)
    h2=$(sha512sum "${target}.new" | cut -d' ' -f1)
    [ "$h1" != "$h2" ] && cp -f "$target" "${target}.old"
fi
mv -f "${target}.new" "$target"
echo "updated" >> "${ASAHI_TEST_LOG}"
"""


class AsahiUpdateM1n1Test(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)

        self.dt_esp = self.root / "asahi,efi-system-partition"
        self.dt_esp.write_bytes(b"11111111-2222-3333-4444-555555555555\x00")

        self.default_conf = self.root / "update-m1n1.default"
        self.boot_dir = self.root / "asahi-boot"
        self.boot_dir.mkdir()
        (self.boot_dir / "m1n1.bin").write_text("M1N1_V201")
        (self.boot_dir / "m1n1.version").write_text("v2.0.1\n")
        (self.boot_dir / "u-boot-nodtb.bin").write_text("UBOOT_202607")
        (self.boot_dir / "u-boot.version").write_text("asahi-v2026.07-3\n")

        self.dtbs_dir = self.root / "dtbs"
        (self.dtbs_dir / "apple").mkdir(parents=True)
        (self.dtbs_dir / "apple" / "t8103-j313.dtb").write_text("DTB_739")

        self.os_release = self.root / "os-release"
        self.os_release.write_text('NAME="freedesktop-dms"\nIMAGE_VERSION=20261220.1\n')

        self.esp = self.root / "esp"
        (self.esp / "m1n1").mkdir(parents=True)
        (self.esp / "m1n1" / "boot.bin").write_text("ORIGINAL_INSTALLER_BOOT_BIN")

        self.m1n1_conf = self.root / "m1n1.conf"
        self.log_file = self.root / "update.log"

        self.fake_update = self.root / "fake-update-m1n1"
        self.fake_update.write_text(FAKE_UPDATE_M1N1)
        self.fake_update.chmod(stat.S_IRWXU)

    def tearDown(self):
        self.tmp.cleanup()

    def run_script(self, extra_env=None):
        env = os.environ.copy()
        env.update(
            {
                "ASAHI_ESP_DT_PATH": str(self.dt_esp),
                "ASAHI_DEFAULT_CONF": str(self.default_conf),
                "ASAHI_BOOT_DIR": str(self.boot_dir),
                "ASAHI_OS_RELEASE": str(self.os_release),
                "ASAHI_KERNEL_RELEASE": "7.3.9-asahi",
                "ASAHI_DTBS_DIR": str(self.dtbs_dir),
                "ASAHI_TARGET_ESP": str(self.esp),
                "ASAHI_M1N1_CONF": str(self.m1n1_conf),
                "ASAHI_UPDATE_M1N1_BIN": str(self.fake_update),
                "ASAHI_TEST_LOG": str(self.log_file),
            }
        )
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            ["/bin/sh", str(SCRIPT)],
            env=env,
            capture_output=True,
            text=True,
            check=True,
        )

    def update_count(self):
        if not self.log_file.exists():
            return 0
        return len(self.log_file.read_text().splitlines())

    def test_fresh_install_updates_and_backs_up_original(self):
        self.run_script()
        self.assertEqual(self.update_count(), 1)
        self.assertEqual(
            (self.esp / "m1n1" / "boot.bin").read_text(),
            "M1N1_V201|UBOOT_202607|DTB_739|",
        )
        self.assertEqual(
            (self.esp / "m1n1" / "boot.bin.old").read_text(),
            "ORIGINAL_INSTALLER_BOOT_BIN",
        )
        stamp = (self.esp / "m1n1" / ".fdms-boot-stamp").read_text()
        self.assertIn("M1N1_VERSION=v2.0.1", stamp)
        self.assertIn("UBOOT_VERSION=asahi-v2026.07-3", stamp)
        self.assertIn("KERNEL_VERSION=7.3.9-asahi", stamp)
        self.assertIn("IMAGE_VERSION=20261220.1", stamp)

    def test_idempotent_rerun_skips_esp_write(self):
        self.run_script()
        self.run_script()
        self.assertEqual(self.update_count(), 1)

    def test_upgrade_refreshes_boot_bin(self):
        self.run_script()
        (self.dtbs_dir / "apple" / "t8103-j313.dtb").write_text("DTB_740")
        self.os_release.write_text("IMAGE_VERSION=20270101.0\n")
        self.run_script({"ASAHI_KERNEL_RELEASE": "7.4.0-asahi"})
        self.assertEqual(self.update_count(), 2)
        self.assertIn("DTB_740", (self.esp / "m1n1" / "boot.bin").read_text())
        self.assertIn(
            "KERNEL_VERSION=7.4.0-asahi",
            (self.esp / "m1n1" / ".fdms-boot-stamp").read_text(),
        )

    def test_refuses_downgrade_on_kernel_m1n1_uboot_or_image_rollback(self):
        # First install newer versions on the ESP
        (self.boot_dir / "m1n1.version").write_text("v2.1.0\n")
        (self.boot_dir / "u-boot.version").write_text("asahi-v2026.10-1\n")
        self.os_release.write_text("IMAGE_VERSION=20270115.0\n")
        self.run_script({"ASAHI_KERNEL_RELEASE": "7.4.0-asahi"})
        self.assertEqual(self.update_count(), 1)
        expected_boot = (self.esp / "m1n1" / "boot.bin").read_text()

        # 1. Older kernel DTBs -> refuse
        (self.dtbs_dir / "apple" / "t8103-j313.dtb").write_text("OLD_DTB")
        res = self.run_script({"ASAHI_KERNEL_RELEASE": "7.3.9-asahi"})
        self.assertIn("refusing downgrade of kernel DTBs", res.stderr)
        self.assertEqual(self.update_count(), 1)
        self.assertEqual((self.esp / "m1n1" / "boot.bin").read_text(), expected_boot)

        # 2. Older m1n1 -> refuse
        (self.boot_dir / "m1n1.version").write_text("v2.0.1\n")
        res = self.run_script({"ASAHI_KERNEL_RELEASE": "7.4.0-asahi"})
        self.assertIn("refusing downgrade of m1n1", res.stderr)
        self.assertEqual(self.update_count(), 1)

        # 3. Older u-boot -> refuse
        (self.boot_dir / "m1n1.version").write_text("v2.1.0\n")
        (self.boot_dir / "u-boot.version").write_text("asahi-v2026.07-3\n")
        res = self.run_script({"ASAHI_KERNEL_RELEASE": "7.4.0-asahi"})
        self.assertIn("refusing downgrade of u-boot", res.stderr)
        self.assertEqual(self.update_count(), 1)

        # 4. Same payloads, older OS image version -> refuse
        (self.boot_dir / "u-boot.version").write_text("asahi-v2026.10-1\n")
        self.os_release.write_text("IMAGE_VERSION=20261220.1\n")
        res = self.run_script({"ASAHI_KERNEL_RELEASE": "7.4.0-asahi"})
        self.assertIn("refusing downgrade of OS image", res.stderr)
        self.assertEqual(self.update_count(), 1)

    def test_asahi_to_aurora_ignores_component_versions_but_not_image_rollback(self):
        self.run_script()
        (self.boot_dir / "m1n1.version").write_text("v1.0.0b23.1\n")
        (self.boot_dir / "u-boot.version").write_text("aurora-2026.07-beta3\n")
        self.os_release.write_text("IMAGE_VERSION=20261201.0\n")
        res = self.run_script({"ASAHI_KERNEL_RELEASE": "7.3.0-aurora"})
        self.assertIn("refusing downgrade of OS image", res.stderr)
        self.assertEqual(self.update_count(), 1)

        self.os_release.write_text("IMAGE_VERSION=20261223.0\n")
        self.run_script({"ASAHI_KERNEL_RELEASE": "7.3.0-aurora"})
        self.assertEqual(self.update_count(), 2)

    def test_m1n1_conf_edit_refreshes_on_same_version(self):
        self.run_script()
        self.assertEqual(self.update_count(), 1)
        self.m1n1_conf.write_text("display=1440x900\n")
        self.run_script()
        self.assertEqual(self.update_count(), 2)
        self.assertIn("display=1440x900", (self.esp / "m1n1" / "boot.bin").read_text())

    def test_disabled_flag_skips_update(self):
        self.default_conf.write_text("M1N1_UPDATE_DISABLED=1\n")
        res = self.run_script()
        self.assertIn("disabled", res.stderr)
        self.assertEqual(self.update_count(), 0)

    def test_non_asahi_system_is_noop(self):
        self.dt_esp.unlink()
        self.run_script()
        self.assertEqual(self.update_count(), 0)


if __name__ == "__main__":
    unittest.main()
