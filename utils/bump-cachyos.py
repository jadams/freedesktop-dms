#!/usr/bin/env python3
"""Move the CachyOS kernel and the NVIDIA driver to what linux-cachyos ships.

    utils/bump-cachyos.py [linux-cachyos commit]   (default: master)

Reads linux-cachyos/PKGBUILD at that commit of github.com/CachyOS/linux-cachyos
and updates, together:

- elements/fdms/kernel/linux-cachyos.bst: the release tarball of
  github.com/CachyOS/linux the PKGBUILD builds (_srcname) and its sha256, the
  localversion (pkgrel) and the commit noted for config-cachyos
- files/fdms/kernel/config-cachyos: linux-cachyos/config at that commit
- patches/gnome-build-meta/0004-*: the NVIDIA driver (_nv_ver), the version
  CachyOS pairs with that kernel. Only the patch's added lines change, so it
  keeps applying.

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
CONFIG = ROOT / "files/fdms/kernel/config-cachyos"
PATCH = next((ROOT / "patches/gnome-build-meta").glob("0004-*.patch"))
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
    patch = PATCH.read_text()

    cur_src = re.search(r"releases/download/(cachyos-[^/]+)/", element).group(1)
    cur_rel = re.search(r'echo "-(\d+)" > localversion\.10-pkgrel', element).group(1)
    cur_commit = re.search(r"linux-cachyos/config at ([0-9a-f]+)", element).group(1)
    cur_nv = re.search(r"^\+  url: nvidia:XFree86/Linux-x86_64/([^/]+)/", patch, re.M).group(1)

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
    rel, nv = var(pkgbuild, "pkgrel"), var(pkgbuild, "_nv_ver")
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

    if config != CONFIG.read_text():
        CONFIG.write_text(config)
        if not changes:
            changes.append("config of linux-cachyos " + commit[:12])
    if changes:
        element = element.replace(f"linux-cachyos/config at {cur_commit}", f"linux-cachyos/config at {commit[:12]}")

    if nv != cur_nv:
        run_url = f"https://us.download.nvidia.com/XFree86/Linux-x86_64/{nv}/NVIDIA-Linux-x86_64-{nv}.run"
        patch = re.sub(r"^\+  url: nvidia:XFree86/Linux-x86_64/[^\n]+$",
                       f"+  url: nvidia:XFree86/Linux-x86_64/{nv}/NVIDIA-Linux-x86_64-{nv}.run", patch, count=1, flags=re.M)
        patch = re.sub(r"^(\+  url: nvidia:[^\n]+\n\+  ref: )[0-9a-f]{64}$", rf"\g<1>{sha256_of(run_url)}", patch, count=1, flags=re.M)
        patch = patch.replace(f"use driver {cur_nv}.", f"use driver {nv}.")
        PATCH.write_text(patch)
        changes.append(f"NVIDIA {cur_nv} → {nv}")
        add_note(f"### NVIDIA {cur_nv} → {nv}\n\nThe boot test has no NVIDIA GPU, so it cannot check the new driver. "
                 "Try it on NVIDIA hardware before merging.\n")

    if not changes:
        print("CachyOS kernel and NVIDIA driver are current", file=sys.stderr)
        return
    ELEMENT.write_text(element)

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
