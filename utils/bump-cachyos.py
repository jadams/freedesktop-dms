#!/usr/bin/env python3
"""Move the CachyOS kernel to what linux-cachyos ships.

    utils/bump-cachyos.py [linux-cachyos commit]   (default: master)

Reads linux-cachyos/PKGBUILD at that commit of github.com/CachyOS/linux-cachyos
and updates, together:

- elements/fdms/kernel/linux-cachyos.bst: the release tarball of
  github.com/CachyOS/linux the PKGBUILD builds (_srcname) and its sha256, the
  localversion (pkgrel), and the download of linux-cachyos/config, which
  names the commit followed

- patches/gnome-build-meta/*-Support-the-CachyOS-kernel.patch: the NVIDIA
  driver CachyOS builds with that kernel (_nv_ver), and NVIDIA's sha256 of it

prepare() is not copied: cachyos-config.sh is a hand-made subset of it. If
prepare() changed between the two commits, its diff is written to
$UPDATE_NOTES (or printed) for a person to look at.

Prints a one-line summary (for the commit message) on stdout, or nothing when
everything is current.
"""

import difflib
import hashlib
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
ELEMENT = ROOT / "elements/fdms/kernel/linux-cachyos.bst"
CONFIG_URL = re.compile(r"(url: github_files:CachyOS/linux-cachyos/raw/)([0-9a-f]{40})(/linux-cachyos/config\n"
                        r"  filename: config-cachyos\n  ref: )([0-9a-f]{64})")
NVIDIA = re.compile(r"(\+  url: nvidia:XFree86/Linux-x86_64/)([0-9.]+)/NVIDIA-Linux-x86_64-\2\.run\n"
                    r"\+  ref: [0-9a-f]{64}\n")
REPO = "https://github.com/CachyOS/linux-cachyos.git"


def run(*args, **kw):
    return subprocess.run(args, check=True, capture_output=True, text=True, **kw).stdout


def sha256_of(url):
    h = hashlib.sha256()
    req = urllib.request.Request(url, headers={"User-Agent": "freedesktop-dms-bump"})
    with urllib.request.urlopen(req, timeout=300) as r:
        while chunk := r.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def nvidia_sha256(ver):
    url = f"https://download.nvidia.com/XFree86/Linux-x86_64/{ver}/NVIDIA-Linux-x86_64-{ver}.run.sha256sum"
    with urllib.request.urlopen(url, timeout=300) as r:
        return re.match(r"[0-9a-f]{64}\b", r.read().decode()).group(0)


def var(pkgbuild, name):
    m = re.search(rf"^{name}=(\S+)", pkgbuild, re.M)
    if not m:
        sys.exit(f"PKGBUILD: no {name}=")
    return m.group(1).strip("'\"")


def function(pkgbuild, name):
    m = re.search(rf"^{name}\(\) {{\n.*?^}}", pkgbuild, re.M | re.S)
    return m.group(0) if m else ""


def add_note(text):
    """Things a person has to do; they keep the update from being merged automatically."""
    notes = os.environ.get("UPDATE_NOTES")
    if notes:
        with open(notes, "a") as f:
            f.write(text + "\n")
    else:
        print(text, file=sys.stderr)


def main():
    rev = sys.argv[1] if len(sys.argv) > 1 else "master"
    element = ELEMENT.read_text()
    (patch_file,) = (ROOT / "patches/gnome-build-meta").glob("*-Support-the-CachyOS-kernel.patch")
    patch = patch_file.read_text()
    cur_nv = NVIDIA.search(patch).group(2)

    cur_src = re.search(r"releases/download/(cachyos-[^/]+)/", element).group(1)
    cur_rel = re.search(r'echo "-(\d+)" > localversion\.10-pkgrel', element).group(1)
    cur_commit = CONFIG_URL.search(element).group(2)

    with tempfile.TemporaryDirectory() as tmp:
        run("git", "clone", "-q", "--filter=blob:none", "--no-checkout", REPO, tmp)
        commit = run("git", "-C", tmp, "rev-parse", f"origin/{rev}" if rev == "master" else rev).strip()
        show = lambda c, p: run("git", "-C", tmp, "show", f"{c}:{p}")
        pkgbuild = show(commit, "linux-cachyos/PKGBUILD")
        config = show(commit, "linux-cachyos/config")
        try:
            old_prepare = function(show(cur_commit, "linux-cachyos/PKGBUILD"), "prepare")
        except subprocess.CalledProcessError:
            old_prepare = None

    if re.search(r"^_rcver=", pkgbuild, re.M):
        print("linux-cachyos master is on a release candidate; not following it", file=sys.stderr)
        return
    major, minor, tagrel = var(pkgbuild, "_major"), var(pkgbuild, "_minor"), var(pkgbuild, "_tagrel")
    rel = var(pkgbuild, "pkgrel")
    src = f"cachyos-{major}.{minor}-{tagrel}"

    changes = []
    if src != cur_src:
        url = f"https://github.com/CachyOS/linux/releases/download/{src}/{src}.tar.gz"
        element = element.replace(f"releases/download/{cur_src}/{cur_src}.tar.gz", f"releases/download/{src}/{src}.tar.gz")
        element = re.sub(r"(\.tar\.gz\n  ref: )[0-9a-f]{64}", rf"\g<1>{sha256_of(url)}", element, count=1)
    cur_ver = re.sub(r"-\d+$", "", cur_src.removeprefix("cachyos-")) + f"-{cur_rel}"
    if (src, rel) != (cur_src, cur_rel):
        changes.append(f"kernel {cur_ver} → {major}.{minor}-{rel}")
    element = re.sub(r'echo "-\d+" > localversion\.10-pkgrel', f'echo "-{rel}" > localversion.10-pkgrel', element)
    element = re.sub(r"(# Same localversion files as the PKGBUILD: )\S+", rf"\g<1>{major}.{minor}-{rel}-cachyos", element)

    nv = var(pkgbuild, "_nv_ver")
    if nv != cur_nv:
        patch = NVIDIA.sub(lambda m: f"{m.group(1)}{nv}/NVIDIA-Linux-x86_64-{nv}.run\n+  ref: {nvidia_sha256(nv)}\n", patch)
        changes.append(f"NVIDIA driver {cur_nv} → {nv}")

    config_sha = hashlib.sha256(config.encode()).hexdigest()
    if config_sha != CONFIG_URL.search(element).group(4) and not changes:
        changes.append("config of linux-cachyos " + commit[:12])
    if changes:
        # the config download names the commit followed (prepare()'s baseline)
        element = CONFIG_URL.sub(lambda m: m.group(1) + commit + m.group(3) + config_sha, element)

    if not changes:
        print("The CachyOS kernel is current", file=sys.stderr)
        return
    ELEMENT.write_text(element)
    patch_file.write_text(patch)

    new_prepare = function(pkgbuild, "prepare")
    if old_prepare is None or old_prepare != new_prepare:
        note = ["### linux-cachyos `prepare()` changed", "",
                "`files/fdms/kernel/cachyos-config.sh` copies part of it by hand; check whether it needs the same change.", "",
                "```diff"]
        note += difflib.unified_diff((old_prepare or "").splitlines(), new_prepare.splitlines(),
                                     f"{cur_commit}/PKGBUILD", f"{commit[:12]}/PKGBUILD", lineterm="")
        note += ["```", ""]
        add_note("\n".join(note) + "\n")

    print("linux-cachyos: " + ", ".join(changes))


if __name__ == "__main__":
    main()
