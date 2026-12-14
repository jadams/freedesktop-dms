#!/bin/bash
# The "gnome-build-meta" group of update.sh: move the gnome-build-meta junction
# to the newest commit of the branch it tracks (a GNOME stable branch, the
# one zirconium and dakota build on; moving to the next one is done by hand),
# check that patches/gnome-build-meta/ still applies and
# refresh it, and keep everything that must match gnome-build-meta in step:
# the freedesktop-sdk junctions (utils/sync-junctions.py) and the bst2
# container image of CI.
#
# When a patch no longer applies, nothing is committed: an issue names the
# patch and the upstream commits that touched its files, and this exits 1.
# When gnome-build-meta changed its package list, a note in the pull request
# shows how, and the update waits for a person.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
junction=elements/gnome-build-meta.bst
patches=patches/gnome-build-meta
url=https://gitlab.gnome.org/GNOME/gnome-build-meta.git

old_ref=$(sed -n 's/^  ref: //p' "${junction}" | head -n1)
old_sha=${old_ref##*-g}
branch=$(sed -n 's/^  track: //p' "${junction}" | head -n1)

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
git clone -q --filter=blob:none "${url}" "${work}/gbm"
gbm() { git -C "${work}/gbm" "$@"; }
new_sha=$(gbm rev-parse "origin/${branch}")
new_ref=$(gbm describe --tags --long --abbrev=40 "${new_sha}")
if [ "${new_sha}" = "${old_sha}" ]; then
    echo "gnome-build-meta is current (${old_ref})"
    exit 0
fi
echo "gnome-build-meta: ${old_ref} → ${new_ref}"

# Apply our patches to the new commit, one at a time to know which one fails
gbm -c advice.detachedHead=false checkout -q "${new_sha}"
for p in "${patches}"/*.patch; do
    if ! gbm -c user.name=update -c user.email=update@invalid am -q --3way "$(realpath "${p}")" 2>"${work}/am.log"; then
        gbm am --abort || true
        name=$(basename "${p}")
        files=$(sed -n 's|^diff --git a/\(.*\) b/.*|\1|p' "${p}" | sort -u)
        {
            echo "\`${name}\` no longer applies to gnome-build-meta ${new_ref}"
            echo "(was ${old_ref}). The update of the gnome-build-meta group waits for it."
            echo
            echo '```'
            cat "${work}/am.log"
            echo '```'
            echo
            echo "Upstream commits since our base that touch its files:"
            echo
            # shellcheck disable=SC2086
            gbm log --format="- [%h](https://gitlab.gnome.org/GNOME/gnome-build-meta/-/commit/%H) %s" \
                "${old_sha}..${new_sha}" -- ${files}
            echo
            echo "Rebase the patch (README.md, \"Patches\"), commit it, and the next run picks the update up."
        } > "${work}/issue.md"
        cat "${work}/issue.md"
        if command -v gh >/dev/null && [ -n "${GH_TOKEN:-}" ]; then
            title="gnome-build-meta: ${name%.patch} no longer applies"
            issue=$(gh issue list --state open --search "in:title \"${title}\"" --json number --jq '.[0].number // empty')
            if [ -n "${issue}" ]; then
                gh issue comment "${issue}" --body-file "${work}/issue.md"
            else
                gh issue create --title "${title}" --body-file "${work}/issue.md"
            fi
        fi
        exit 1
    fi
done

# Our image replaces gnome-build-meta's package list with fdms/deps.bst, so
# what it adds to or drops from that list reaches us only by hand: leave a
# note, which keeps the update from merging by itself (open-update-pr.sh).
# (Its deps-x86_64.bst is included by ours, so changes there reach us.)
if ! gbm diff --quiet "${old_sha}" "${new_sha}" -- elements/gnomeos-deps/deps.bst; then
    {
        echo "### gnome-build-meta changed its package list"
        echo
        echo "Our image uses \`elements/fdms/deps.bst\` instead of these. Carry over what"
        echo "fits (or nothing), push it to this branch, and merge."
        echo
        echo '```diff'
        gbm diff "${old_sha}" "${new_sha}" -- elements/gnomeos-deps/deps.bst
        echo '```'
    } >> "${UPDATE_NOTES:-/dev/stderr}"
fi

# Refresh the patches against the new base, so offsets do not pile up
rm "${patches}"/*.patch
gbm -c core.abbrev=9 format-patch -q --zero-commit --no-signature --numbered -o "$(realpath "${patches}")" "${new_sha}..HEAD"
sed -i "s|^  ref: ${old_ref}\$|  ref: ${new_ref}|" "${junction}"
git add "${junction}" "${patches}"
git commit -q -m "gnome-build-meta: ${old_ref} → ${new_ref}" \
    -m "$(gbm log --reverse --format='- %s' "${old_sha}..${new_sha}")"

# What must move with it, from the new (unpatched) tree
gbm -c advice.detachedHead=false checkout -q "${new_sha}"
python3 utils/sync-junctions.py "${work}/gbm" >/dev/null
if ! git diff --quiet -- elements/freedesktop-sdk.bst elements/freedesktop-sdk-extra.bst elements/plugins; then
    from=$(git show HEAD:elements/freedesktop-sdk.bst | sed -n 's/^  ref: freedesktop-sdk-\(.*\)-[0-9]*-g.*/\1/p')
    to=$(sed -n 's/^  ref: freedesktop-sdk-\(.*\)-[0-9]*-g.*/\1/p' elements/freedesktop-sdk.bst)
    msg="freedesktop-sdk junctions: as in gnome-build-meta"
    [ "${from}" != "${to}" ] && msg="freedesktop-sdk: ${from} → ${to} (as in gnome-build-meta)"
    git diff --quiet -- elements/plugins || msg="${msg}; BuildStream plugins as in gnome-build-meta"
    git add elements/plugins
    git commit -q -m "${msg}" -- elements/freedesktop-sdk.bst elements/freedesktop-sdk-extra.bst elements/plugins
fi

# The kernel config scripts the kernel downloads from freedesktop-sdk
# (files/linux/): at the commit of our freedesktop-sdk junction
fdsdk_sha=$(sed -n 's/^  ref: .*-g\([0-9a-f]\{40\}\)$/\1/p' elements/freedesktop-sdk.bst)
kernel=elements/fdms/kernel/linux-cachyos.bst
for f in fdsdk-config.sh config-utils.sh; do
    sha=$(curl -fsSL "https://gitlab.com/freedesktop-sdk/freedesktop-sdk/-/raw/${fdsdk_sha}/files/linux/${f}" | sha256sum | cut -c1-64)
    FDSDK_SHA="${fdsdk_sha}" FILE="${f}" SHA="${sha}" python3 - "${kernel}" <<'PY'
import os, re, sys
p = sys.argv[1]
text = open(p).read()
pat = re.compile(r"(url: gitlab:freedesktop-sdk/freedesktop-sdk/-/raw/)[0-9a-f]{40}(/files/linux/"
                 + re.escape(os.environ["FILE"]) + r"\n  filename: \S+\n  ref: )[0-9a-f]{64}")
text, n = pat.subn(lambda m: m.group(1) + os.environ["FDSDK_SHA"] + m.group(2) + os.environ["SHA"], text)
if n != 1:
    sys.exit(f"{p}: no download of {os.environ['FILE']}")
open(p, "w").write(text)
PY
done
if ! git diff --quiet -- "${kernel}"; then
    git commit -q -m "linux-cachyos: freedesktop-sdk's kernel config scripts at ${fdsdk_sha:0:9}" -- "${kernel}"
fi

# The bst2 image of CI (.github/bst2-image): follow gnome-build-meta when it
# moves its own. (Not in the workflow files: the update job's token may not
# change those.)
image_id() { gbm show "$1:.gitlab-ci.yml" | sed -n 's/^  DOCKER_IMAGE_ID: "\(.*\)"/\1/p'; }
old_image=$(image_id "${old_sha}")
new_image=$(image_id "${new_sha}")
if [ -n "${new_image}" ] && [ "${old_image}" != "${new_image}" ]; then
    sed -i "s|\(/bst2:\)[0-9a-f]*\$|\1${new_image}|" .github/bst2-image
    git commit -q -m "CI: bst2 image ${new_image:0:12}, as in gnome-build-meta" -- .github/bst2-image
fi
