"""Unit tests for QEMU command construction in .github/scripts/boot-test.py."""

import argparse
import importlib.util
import pathlib
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
BOOT_TEST_PATH = REPO_ROOT / ".github" / "scripts" / "boot-test.py"

spec = importlib.util.spec_from_file_location("boot_test", BOOT_TEST_PATH)
boot_test = importlib.util.module_from_spec(spec)
spec.loader.exec_module(boot_test)


class BootTestQemuCmdTest(unittest.TestCase):
    def make_args(self, **overrides):
        defaults = dict(
            arch="x86_64",
            accel="auto",
            memory="6G",
            secure_firmware=False,
            credential=[],
        )
        defaults.update(overrides)
        return argparse.Namespace(**defaults)

    def test_x86_64_cmd(self):
        cmd = boot_test.build_qemu_cmd(
            self.make_args(arch="x86_64"),
            "/fw/code.fd",
            "/fw/vars.fd",
            ["-drive", "file=iso.iso,media=cdrom,readonly=on"],
            "/out/serial.log",
            "/out/report.log",
            "/tmp/qmp.sock",
            "#!/bin/bash\n",
        )
        self.assertEqual(cmd[0], "qemu-system-x86_64")
        self.assertIn("q35", cmd)
        self.assertIn("virtio-vga", cmd)

    def test_aarch64_tcg_cmd(self):
        cmd = boot_test.build_qemu_cmd(
            self.make_args(arch="aarch64", accel="tcg"),
            "/usr/share/AAVMF/AAVMF_CODE.fd",
            "/tmp/vars.fd",
            [],
            "/out/serial.log",
            "/out/report.log",
            "/tmp/qmp.sock",
            "#!/bin/bash\n",
        )
        self.assertEqual(cmd[0], "qemu-system-aarch64")
        self.assertIn("tcg,thread=multi", cmd)
        self.assertIn("virt,gic-version=3", cmd)
        self.assertIn("neoverse-n2,pauth=off", cmd)
        self.assertIn("virtio-gpu-pci", cmd)
        self.assertIn("virtio-net-pci,netdev=net0,romfile=", cmd)
        self.assertNotIn("virtio-vga", cmd)

    def test_aarch64_kvm_cmd(self):
        cmd = boot_test.build_qemu_cmd(
            self.make_args(arch="aarch64", accel="kvm"),
            "/usr/share/AAVMF/AAVMF_CODE.fd",
            "/tmp/vars.fd",
            [],
            "/out/serial.log",
            "/out/report.log",
            "/tmp/qmp.sock",
            "#!/bin/bash\n",
        )
        self.assertEqual(cmd[0], "qemu-system-aarch64")
        self.assertIn("-enable-kvm", cmd)
        self.assertIn("virt,gic-version=host", cmd)
        self.assertIn("host", cmd)


if __name__ == "__main__":
    unittest.main()
