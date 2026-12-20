"""Unit tests for multi-arch sysupdate publishing and pruning."""

import os
import pathlib
import stat
import subprocess
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / ".github" / "scripts" / "publish-sysupdate.sh"

FAKE_AWS = """#!/usr/bin/env python3
import fnmatch, os, pathlib, shutil, sys

args = sys.argv[1:]
# Strip --endpoint-url <val>
clean = []
i = 0
while i < len(args):
    if args[i] == "--endpoint-url":
        i += 2
    else:
        clean.append(args[i])
        i += 1

assert clean[0] == "s3", clean
cmd = clean[1]
rest = clean[2:]
bucket_root = pathlib.Path(os.environ["FAKE_S3_DIR"])

def s3_path(uri):
    assert uri.startswith("s3://"), uri
    return bucket_root / uri[len("s3://"):]

if cmd == "cp":
    recursive = False
    excludes = []
    includes = []
    pos = []
    i = 0
    while i < len(rest):
        a = rest[i]
        if a == "help":
            sys.exit(0)
        elif a == "--recursive":
            recursive = True
            i += 1
        elif a == "--only-show-errors":
            i += 1
        elif a in ("--cache-control", "--progress-frequency"):
            i += 2
        elif a == "--progress-multiline":
            i += 1
        elif a == "--exclude":
            excludes.append(rest[i + 1])
            i += 2
        elif a == "--include":
            includes.append(rest[i + 1])
            i += 2
        else:
            pos.append(a)
            i += 1
    src, dst = pos
    if recursive:
        if src.startswith("s3://"):
            sdir = s3_path(src)
            ddir = pathlib.Path(dst)
            ddir.mkdir(parents=True, exist_ok=True)
            if sdir.exists():
                for p in sdir.iterdir():
                    if not p.is_file():
                        continue
                    name = p.name
                    if excludes and any(fnmatch.fnmatch(name, pat) for pat in excludes):
                        if not any(fnmatch.fnmatch(name, pat) for pat in includes):
                            continue
                    shutil.copy2(p, ddir / name)
        else:
            sdir = pathlib.Path(src)
            ddir = s3_path(dst)
            ddir.mkdir(parents=True, exist_ok=True)
            for p in sdir.iterdir():
                if p.is_file():
                    shutil.copy2(p, ddir / p.name)
    else:
        sp = s3_path(src) if src.startswith("s3://") else pathlib.Path(src)
        dp = s3_path(dst) if dst.startswith("s3://") else pathlib.Path(dst)
        dp.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(sp, dp)
elif cmd == "rm":
    uri = [a for a in rest if a.startswith("s3://")][0]
    p = s3_path(uri)
    if p.exists():
        p.unlink()
elif cmd == "ls":
    uri = [a for a in rest if a.startswith("s3://")][0]
    d = s3_path(uri)
    if d.exists():
        for p in sorted(d.iterdir()):
            print(p.name)
else:
    raise SystemExit(f"unsupported aws s3 cmd: {cmd}")
"""

FAKE_GPG = """#!/usr/bin/env python3
import pathlib, sys
out = None
for i, a in enumerate(sys.argv):
    if a == "--output":
        out = pathlib.Path(sys.argv[i + 1])
assert out is not None
out.write_bytes(b"FAKE-SIG")
"""


class PublishSysupdateMultiArchTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)
        self.bin_dir = self.root / "bin"
        self.bin_dir.mkdir()
        for name, body in [("aws", FAKE_AWS), ("gpg", FAKE_GPG)]:
            p = self.bin_dir / name
            p.write_text(body)
            p.chmod(stat.S_IRWXU)

        self.s3_dir = self.root / "s3"
        self.bucket_dir = self.s3_dir / "fdms" / "nightly" / "sysupdate"
        self.bucket_dir.mkdir(parents=True)

    def tearDown(self):
        self.tmp.cleanup()

    def publish(self, arch, version, filenames):
        workdir = self.root / f"run-{arch}-{version}"
        upd = workdir / "update-images"
        upd.mkdir(parents=True)
        for name in filenames:
            (upd / name).write_text(f"payload-{arch}-{version}-{name}")

        env = os.environ.copy()
        env.update(
            {
                "PATH": f"{self.bin_dir}:{env['PATH']}",
                "FAKE_S3_DIR": str(self.s3_dir),
                "BUILD_ARCH": arch,
                "IMAGE_VERSION": version,
                "S3_ENDPOINT": "https://example.invalid",
                "S3_BUCKET": "fdms",
                "S3_PREFIX": "nightly/sysupdate",
                "KEEP_VERSIONS": "2",
                "GITHUB_WORKSPACE": str(self.root),
            }
        )
        return subprocess.run(
            ["bash", str(SCRIPT)],
            cwd=workdir,
            env=env,
            capture_output=True,
            text=True,
            check=True,
        )

    def test_multi_arch_coexists_and_prunes_per_arch(self):
        # Seed a legacy unprefixed x86_64 manifest to test seamless migration
        legacy_file = "gnomeos_usr_x86-64_nightly.20261218.0.efi"
        (self.bucket_dir / legacy_file).write_text("legacy-x86")
        (self.bucket_dir / "SHA256SUMS.version.nightly.20261218.0").write_text(
            f"0000  {legacy_file}\n"
        )

        # Publish aarch64 v1
        self.publish("aarch64", "nightly.20261219.0", ["gnomeos_usr_arm64_nightly.20261219.0.efi"])
        # Publish x86_64 v1 and v2 -> legacy x86_64 should be pruned, aarch64 v1 MUST survive
        self.publish("x86_64", "nightly.20261219.0", ["gnomeos_usr_x86-64_nightly.20261219.0.efi"])
        self.publish("x86_64", "nightly.20261220.0", ["gnomeos_usr_x86-64_nightly.20261220.0.efi"])

        sums = (self.bucket_dir / "SHA256SUMS").read_text()
        self.assertIn("gnomeos_usr_arm64_nightly.20261219.0.efi", sums)
        self.assertIn("gnomeos_usr_x86-64_nightly.20261219.0.efi", sums)
        self.assertIn("gnomeos_usr_x86-64_nightly.20261220.0.efi", sums)
        self.assertNotIn(legacy_file, sums)

        # Legacy x86_64 file and manifest were pruned, aarch64 stayed intact
        self.assertFalse((self.bucket_dir / legacy_file).exists())
        self.assertFalse((self.bucket_dir / "SHA256SUMS.version.nightly.20261218.0").exists())
        self.assertTrue((self.bucket_dir / "gnomeos_usr_arm64_nightly.20261219.0.efi").exists())
        self.assertTrue((self.bucket_dir / "SHA256SUMS.gpg").exists())

        # Publish two more aarch64 versions -> aarch64 v1 pruned, x86_64 v1 & v2 untouched
        self.publish("aarch64", "nightly.20261220.0", ["gnomeos_usr_arm64_nightly.20261220.0.efi"])
        self.publish("aarch64", "nightly.20261221.0", ["gnomeos_usr_arm64_nightly.20261221.0.efi"])

        sums = (self.bucket_dir / "SHA256SUMS").read_text()
        self.assertNotIn("gnomeos_usr_arm64_nightly.20261219.0.efi", sums)
        self.assertIn("gnomeos_usr_arm64_nightly.20261220.0.efi", sums)
        self.assertIn("gnomeos_usr_arm64_nightly.20261221.0.efi", sums)
        self.assertIn("gnomeos_usr_x86-64_nightly.20261219.0.efi", sums)
        self.assertIn("gnomeos_usr_x86-64_nightly.20261220.0.efi", sums)
        self.assertFalse((self.bucket_dir / "gnomeos_usr_arm64_nightly.20261219.0.efi").exists())
        self.assertTrue((self.bucket_dir / "gnomeos_usr_x86-64_nightly.20261219.0.efi").exists())


if __name__ == "__main__":
    unittest.main()
