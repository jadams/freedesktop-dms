#!/usr/bin/env python3
"""Move the Sunshine extension to Sunshine's newest stable release.

    utils/bump-sunshine.py [tag]   (default: the latest non-prerelease)

Updates, together:

- elements/fdms/sysext/sunshine/sunshine.bst: the Sunshine ref, every
  git_module ref (from the gitlinks of the release, nested ones from their
  parent submodule), BUILD_VERSION and COMMIT, and the npm sources
  (utils/generate-sunshine-npm-sources.py)
- elements/fdms/sysext/sunshine/ffmpeg.bst: build-deps at the commit that
  release pins in third-party/build-deps, its FFmpeg submodules, and the CPM
  packages of its package-lock.cmake

Submodules added to or removed from the release, and a moved AMF submodule
(ffmpeg.bst takes AMF's headers from a release tarball), are not handled:
they are written to $UPDATE_NOTES (or printed) for a person.

Prints a one-line summary (for the commit message), or nothing when current.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SUNSHINE = ROOT / "elements/fdms/sysext/sunshine/sunshine.bst"
FFMPEG = ROOT / "elements/fdms/sysext/sunshine/ffmpeg.bst"
ALIASES = {"github:": "https://github.com/"}
# Submodules of Sunshine that sunshine.bst leaves out on purpose
UNUSED_SUBMODULES = {
    "third-party/ViGEmClient",  # Windows gamepad driver client
}

# git_repo/git_module source blocks: "- kind: ...\n  url: ...\n ... ref: ..."
SOURCE = re.compile(r"^- kind: (?P<kind>git_repo|git_module)\n(?P<body>(?:  .*\n)+)", re.M)


def run(*args, cwd=None):
    return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True).stdout


def api(path):
    req = urllib.request.Request(f"https://api.github.com/{path}", headers={"Accept": "application/vnd.github+json"})
    if os.environ.get("GH_TOKEN"):
        req.add_header("Authorization", f"Bearer {os.environ['GH_TOKEN']}")
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def real_url(url):
    for alias, prefix in ALIASES.items():
        if url.startswith(alias):
            return prefix + url[len(alias):]
    return url


def field(body, name):
    m = re.search(rf"^  {name}: (.+)$", body, re.M)
    return m.group(1).strip() if m else None


def sources(text):
    for m in SOURCE.finditer(text):
        yield m, m["kind"], m["body"]


def set_ref(text, m, new_ref):
    body = re.sub(r"^  ref: .*$", f"  ref: {new_ref}", m["body"], count=1, flags=re.M)
    return text[:m.start("body")] + body + text[m.end("body"):]


class Clones:
    def __init__(self, tmp):
        self.tmp, self.repos = pathlib.Path(tmp), {}

    def get(self, url):
        if url not in self.repos:
            d = self.tmp / str(len(self.repos))
            run("git", "clone", "-q", "--filter=blob:none", "--no-checkout", url, str(d))
            self.repos[url] = d
        return self.repos[url]

    def gitlink(self, url, commit, path):
        out = run("git", "ls-tree", commit, path, cwd=self.get(url)).split()
        if len(out) < 3 or out[1] != "commit":
            return None
        return out[2]

    def describe(self, url, commit):
        return run("git", "describe", "--tags", "--long", "--abbrev=40", commit, cwd=self.get(url)).strip()


def tag_ref(url, tag):
    """git-describe ref of a tag without cloning: <tag>-0-g<commit>."""
    out = dict(reversed(line.split("\t")) for line in run("git", "ls-remote", url, f"refs/tags/{tag}", f"refs/tags/{tag}^{{}}").splitlines())
    sha = out.get(f"refs/tags/{tag}^{{}}") or out.get(f"refs/tags/{tag}")
    if not sha:
        sys.exit(f"{url}: no tag {tag}")
    return f"{tag}-0-g{sha}"


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else api("repos/LizardByte/Sunshine/releases/latest")["tag_name"]
    sunshine = SUNSHINE.read_text()
    ffmpeg = FFMPEG.read_text()
    notes = []

    main_src = next(m for m, kind, _ in sources(sunshine) if kind == "git_repo")
    old_ref = field(main_src["body"], "ref")
    old_tag = re.sub(r"-\d+-g[0-9a-f]{40}$", "", old_ref)
    if old_tag == tag:
        print(f"Sunshine is current ({tag})", file=sys.stderr)
        return

    with tempfile.TemporaryDirectory() as tmp:
        clones = Clones(tmp)
        sun_url = real_url(field(main_src["body"], "url"))
        new_ref = clones.describe(sun_url, f"refs/tags/{tag}")
        commit = new_ref.rsplit("-g", 1)[1]

        # Sunshine and its submodules; nested ones live in their parent's tree
        sunshine = set_ref(sunshine, main_src, new_ref)
        modules = {}  # path -> (url, new commit)
        while True:
            pending = [(m, b) for m, kind, b in sources(sunshine)
                       if kind == "git_module" and field(b, "path") not in modules]
            if not pending:
                break
            m, body = pending[0]
            path, url = field(body, "path"), real_url(field(body, "url"))
            parent = max((p for p in modules if path.startswith(p + "/")), key=len, default=None)
            if parent:
                new = clones.gitlink(modules[parent][0], modules[parent][1], path[len(parent) + 1:])
            else:
                new = clones.gitlink(sun_url, commit, path)
            if new is None:
                notes.append(f"- `{path}` is not a submodule of Sunshine {tag} any more; remove its git_module source.")
                new = field(body, "ref")
            modules[path] = (url, new)
            sunshine = set_ref(sunshine, m, new)

        gitmodules = run("git", "show", f"{commit}:.gitmodules", cwd=clones.get(sun_url))
        for path in re.findall(r"^\s*path = (.+)$", gitmodules, re.M):
            if path not in modules and path not in UNUSED_SUBMODULES:
                notes.append(f"- Sunshine {tag} has a new submodule `{path}`; add a git_module source for it.")

        sunshine = re.sub(r"^(  BUILD_VERSION: ).*$", rf"\g<1>'{tag.removeprefix('v')}'", sunshine, flags=re.M)
        sunshine = re.sub(r"^(  COMMIT: ).*$", rf"\g<1>{commit}", sunshine, flags=re.M)
        SUNSHINE.write_text(sunshine)

        # ffmpeg.bst: build-deps at the commit Sunshine pins
        bd_url, bd_commit = modules["third-party/build-deps"]
        bd_src = next(m for m, kind, _ in sources(ffmpeg) if kind == "git_repo")
        old_bd = field(bd_src["body"], "ref").rsplit("-g", 1)[1]
        ffmpeg = set_ref(ffmpeg, bd_src, clones.describe(bd_url, bd_commit))
        for m, kind, body in list(sources(ffmpeg)):
            if kind != "git_module":
                continue
            m = next(x for x, k, b in sources(ffmpeg) if k == "git_module" and field(b, "path") == field(body, "path"))
            new = clones.gitlink(bd_url, bd_commit, field(body, "path"))
            if new is None:
                notes.append(f"- `{field(body, 'path')}` is not a submodule of build-deps any more; remove its git_module source from ffmpeg.bst.")
                continue
            ffmpeg = set_ref(ffmpeg, m, new)
        amf_old = clones.gitlink(bd_url, old_bd, "third-party/FFmpeg/AMF")
        amf_new = clones.gitlink(bd_url, bd_commit, "third-party/FFmpeg/AMF")
        if amf_old != amf_new:
            notes.append(f"- build-deps moved its AMF submodule ({(amf_old or 'none')[:9]} → {(amf_new or 'none')[:9]}); update the AMF headers tarball in ffmpeg.bst to that release.")

        lock = run("git", "show", f"{bd_commit}:package-lock.cmake", cwd=clones.get(bd_url))
        cpm = {
            "cpm/nv-codec-headers-11": "NV_CODEC_HEADERS_11_TAG",
            "cpm/nv-codec-headers-12": "NV_CODEC_HEADERS_12_TAG",
            "cpm/nv-codec-headers-13": "NV_CODEC_HEADERS_13_TAG",
            "cpm/nv-codec-headers-13.1": "NV_CODEC_HEADERS_13_1_TAG",
            "cpm/libva": "LIBVA_VERSION",
        }
        for directory, variable in cpm.items():
            v = re.search(rf"^set\({variable} (\S+)\)", lock, re.M)
            if not v:
                notes.append(f"- build-deps' package-lock.cmake has no `{variable}` any more; check `{directory}` in ffmpeg.bst.")
                continue
            m = next(x for x, k, b in sources(ffmpeg) if k == "git_repo" and field(b, "directory") == directory)
            ffmpeg = set_ref(ffmpeg, m, tag_ref(real_url(field(m["body"], "url")), v.group(1)))
        for name in re.findall(r"^CPMDeclarePackage\((\w+)", lock, re.M):
            if not any(name == v.lower().removesuffix("_tag").removesuffix("_version") for v in cpm.values()):
                notes.append(f"- build-deps declares a new CPM package `{name}`; add it to ffmpeg.bst.")
        FFMPEG.write_text(ffmpeg)

    run(sys.executable, str(ROOT / "utils/generate-sunshine-npm-sources.py"), tag)

    if notes:
        text = f"### Sunshine {tag}: needs a person\n\n" + "\n".join(notes) + "\n"
        if os.environ.get("UPDATE_NOTES"):
            with open(os.environ["UPDATE_NOTES"], "a") as f:
                f.write(text + "\n")
        else:
            print(text, file=sys.stderr)
    print(f"sunshine: {old_tag} → {tag}")


if __name__ == "__main__":
    main()
