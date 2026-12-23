#!/usr/bin/env python3
"""Move elements pinned to release downloads to their projects' latest release.

    utils/bump-release.py [name ...]   (default: all of RELEASES)

For each entry in RELEASES: find the newest stable release, and if it differs
from the version in the element, replace that version in every url (and
base-dir) of the element and pin the new downloads by sha256 (or, for
entries with an update function, let it rewrite the element).

Prints one line per element moved ("coolercontrold: 5.2.0 → 5.3.0").
"""

import hashlib
import json
import pathlib
import re
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
ALIASES = dict(re.findall(r"^  ([a-z0-9_]+): (https://\S+)$", (ROOT / "include/aliases.yml").read_text(), re.M))


def fetch(url, headers=None):
    req = urllib.request.Request(url, headers={"User-Agent": "freedesktop-dms-bump", **(headers or {})})
    return urllib.request.urlopen(req, timeout=300)


def gitlab_latest(project):
    with fetch(f"https://gitlab.com/api/v4/projects/{project}/releases?per_page=20") as r:
        # numeric tags only: prereleases (5.3.0-rc1) are listed like releases
        return next(x["tag_name"] for x in json.load(r)
                    if not x.get("upcoming_release") and re.fullmatch(r"\d+(\.\d+)+", x["tag_name"]))


CUDA_REDIST = "https://developer.download.nvidia.com/compute/cuda/redist/"


def cuda_latest(major="13"):
    """Newest CUDA release in the major series the Sunshine build is set up for."""
    with fetch(CUDA_REDIST) as r:
        versions = set(re.findall(r"redistrib_(\d+\.\d+\.\d+)\.json", r.read().decode()))
    return max((v for v in versions if v.split(".")[0] == major), key=lambda v: [int(x) for x in v.split(".")])


def cuda_update(path, text, current, latest):
    """Each tar source in its component's directory: path and sha256 from the manifest."""
    with fetch(f"{CUDA_REDIST}redistrib_{latest}.json") as r:
        manifest = json.load(r)

    def source(m):
        block = m.group(0)
        component = re.search(r"^  directory: (\S+)$", block, re.M).group(1)
        entry = manifest[component]["linux-x86_64"]
        block = re.sub(r"^(  url: nvidia_cuda_redist:)\S+$", rf"\g<1>{entry['relative_path']}", block, flags=re.M)
        return re.sub(r"^(  ref: )[0-9a-f]{64}$", rf"\g<1>{entry['sha256']}", block, flags=re.M)

    text = re.sub(r"^- kind: tar\n(?:  .*\n)+", source, text, flags=re.M)
    return text.replace(f"redistrib_{current}.json", f"redistrib_{latest}.json")


# element: (current version in the element, newest version, how to update)
RELEASES = {
    "coolercontrold": dict(
        element="elements/fdms/sysext/coolercontrold.bst",
        current=r"/coolercontrol/([0-9.]+)/coolercontrol-",
        latest=lambda: gitlab_latest(30707566)),
    "cuda": dict(
        element="elements/fdms/sysext/sunshine/cuda.bst",
        current=r"redistrib_([0-9.]+)\.json",
        latest=cuda_latest,
        update=cuda_update),
}


def sha256_of(url):
    for alias, prefix in ALIASES.items():
        if url.startswith(alias + ":"):
            url = prefix + url[len(alias) + 1:]
            break
    h = hashlib.sha256()
    with fetch(url) as r:
        while chunk := r.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def bump(name, spec):
    path = ROOT / spec["element"]
    text = path.read_text()
    current = re.search(spec["current"], text).group(1)
    latest = spec["latest"]()
    if latest == current:
        return None
    if "update" in spec:
        path.write_text(spec["update"](path, text, current, latest))
        return f"{name}: {current} → {latest}"

    def source(m):
        block = m.group(0)
        if current not in block:
            return block
        block = block.replace(current, latest)
        url = re.search(r"^\s*url: (\S+)$", block, re.M).group(1)
        return re.sub(r"^(\s*ref: )[0-9a-f]{64}$", rf"\g<1>{sha256_of(url)}", block, count=1, flags=re.M)

    # one source = "- kind: ..." up to the next source or top-level key
    text = re.sub(r"^- kind: (?:tar|zip|remote)\n(?:(?!- kind:)[ #].*\n|\n)*", source, text, flags=re.M)
    path.write_text(text)
    return f"{name}: {current} → {latest}"


def main():
    names = sys.argv[1:] or list(RELEASES)
    for name in names:
        line = bump(name, RELEASES[name])
        if line:
            print(line)
        else:
            print(f"{name} is current", file=sys.stderr)


if __name__ == "__main__":
    main()
