#!/usr/bin/env python3
"""Regenerate our freedesktop-sdk junctions from gnome-build-meta's.

    utils/sync-junctions.py <gnome-build-meta checkout>

gnome-build-meta.bst overrides gnome-build-meta's own freedesktop-sdk.bst and
freedesktop-sdk-extra.bst junctions with ours (so the CachyOS kernel override
reaches everything), which means ours must stay what gnome-build-meta's are:
the same freedesktop-sdk version, options and overrides. This rewrites them
from the given checkout:

- freedesktop-sdk-extra.bst: copied as it is
- freedesktop-sdk.bst: override targets inside gnome-build-meta point into
  gnome-build-meta.bst:, and our own overrides (FDMS_OVERRIDES) are added.

Prints which files changed.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

FDMS_OVERRIDES = """
    # freedesktop-dms: CachyOS kernel built from source instead of the fdsdk kernel
    components/linux.bst: fdms/kernel/linux-cachyos.bst
    # gnome-build-meta has its own iio-sensor-proxy; zirconium's iio-niri
    # depends on freedesktop-sdk's, and the image must have only one
    components/iio-sensor-proxy.bst: gnome-build-meta.bst:gnomeos-deps/iio-sensor-proxy.bst
"""


def fdsdk(text):
    out, in_overrides, added = [], False, False
    for line in text.splitlines(keepends=True):
        if re.match(r"^  overrides:\s*$", line):
            in_overrides = True
        elif in_overrides and re.match(r"^\S", line):
            in_overrides = False
        m = re.match(r"^(    \S+: )(\S+)(\s*)$", line) if in_overrides else None
        if m and ":" not in m.group(2):
            line = f"{m.group(1)}gnome-build-meta.bst:{m.group(2)}{m.group(3)}"
        out.append(line)
        # ours go after the kernel module certificate, which they replace the use of
        if m and m.group(1).strip() == "components/linux-module-cert.bst:" and not added:
            out.append(FDMS_OVERRIDES)
            added = True
    if not added:
        sys.exit("freedesktop-sdk.bst: no components/linux-module-cert.bst override to put ours after")
    return "".join(out)


def main():
    gbm = pathlib.Path(sys.argv[1])
    same = lambda t: t
    files = [("freedesktop-sdk.bst", fdsdk), ("freedesktop-sdk-extra.bst", same)]
    # (Our BuildStream plugin junctions, plugins/*.bst, are internal to our
    # project and need not match gnome-build-meta's.)
    for name, transform in files:
        new = transform((gbm / "elements" / name).read_text())
        ours = ROOT / "elements" / name
        if ours.read_text() != new:
            ours.write_text(new)
            print(f"elements/{name}")


if __name__ == "__main__":
    main()
