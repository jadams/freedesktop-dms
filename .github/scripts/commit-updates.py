#!/usr/bin/env python3
"""Commit each changed element separately, with the version change as message.

    commit-updates.py [path ...]

Looks at the uncommitted changes under elements/ (or the given paths) and
makes one commit per file: "niri: v26.04 → v26.06" when the first source's
ref changed, "<name>: refresh sources" when only the later sources did (for
example cargo2 or go_mod_vendor lists regenerated from the lock file). Other
changed files (patches, configs) are committed with the element they belong
to only when passed together, as "path1 path2" in one argument.
"""

import re
import subprocess
import sys

REF = re.compile(r"^\s*ref:\s*(\S+)", re.M)
# git-describe refs: <tag>-<commits since tag>-g<sha>
DESCRIBE = re.compile(r"^(?P<tag>.+)-(?P<n>\d+)-g(?P<sha>[0-9a-f]{40})$")


def git(*args, check=True):
    return subprocess.run(["git", *args], check=check, capture_output=True, text=True).stdout


def pretty(ref):
    m = DESCRIBE.match(ref)
    if not m:
        return ref[:12] if re.fullmatch(r"[0-9a-f]{40,64}", ref) else ref
    if m["n"] == "0":
        return m["tag"]
    return f"{m['tag']}+{m['n']} ({m['sha'][:9]})"


def first_ref(text):
    m = REF.search(text or "")
    return m.group(1) if m else None


def element_name(path):
    return path.rsplit("/", 1)[-1].removesuffix(".bst")


def message(paths):
    bst = next((p for p in paths if p.endswith(".bst")), paths[0])
    old = first_ref(git("show", f"HEAD:{bst}", check=False))
    new = first_ref(open(bst).read())
    name = element_name(bst)
    if old and new and old != new:
        return f"{name}: {pretty(old)} → {pretty(new)}"
    return f"{name}: refresh sources"


def main():
    groups = [arg.split() for arg in sys.argv[1:]]
    if not groups:
        changed = git("diff", "--name-only", "HEAD", "--", "elements").split()
        groups = [[p] for p in sorted(changed)]
    made = 0
    for paths in groups:
        if not git("status", "--porcelain", "--", *paths).strip():
            continue
        git("add", "--", *paths)
        msg = message(paths)
        git("commit", "-q", "-m", msg, "--", *paths)
        print(msg)
        made += 1
    print(f"{made} commits", file=sys.stderr)


if __name__ == "__main__":
    main()
