#!/bin/bash
# Update one group of pinned sources and commit each change on HEAD.
#
#     .github/scripts/update.sh <group>
#
# Groups: elements, gnome-build-meta, kernel, sunshine, releases, cuda,
# zirconium. Run by .github/workflows/update.yml; also works locally with
# `bst` on PATH. Notes for a person (things a script could not do) are
# appended to $UPDATE_NOTES, which open-update-pr.sh adds to the pull request.
# See README.md, "Keeping up to date".
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
scripts=.github/scripts
group=${1:?group}
export UPDATE_NOTES="${UPDATE_NOTES:-/dev/stderr}"

# Elements that a group other than "elements" keeps up to date, because a
# plain `bst source track` cannot (stable releases only, generated sources,
# versions that must move together).
not_elements='^elements/fdms/(kernel/|sysext/)|/(ghostty|zig|maple-mono)\.bst$'

# Commit what a bump script changed under the given paths, with its summary.
# (The scripts run in assignments, msg=$(...), so that set -e sees them fail.)
commit() {
    local msg=$1
    shift
    [ -n "${msg}" ] || return 0
    git add -- "$@"
    git commit -q -m "${msg}" -- "$@"
    echo "${msg}"
}

case "${group}" in
elements)
    # kimageformats needs extra-cmake-modules of its own version (KDE releases
    # them together), which comes from freedesktop-sdk: keep it on that series
    fdsdk=$(grep -m1 -oE 'ref: freedesktop-sdk-.*-g[0-9a-f]{40}' elements/freedesktop-sdk.bst | grep -oE '[0-9a-f]{40}$')
    ecm=$(curl -fsSL "https://gitlab.com/freedesktop-sdk/freedesktop-sdk/-/raw/${fdsdk}/elements/components/extra-cmake-modules.bst" |
        sed -n 's/^ *ref: v\([0-9]*\.[0-9]*\)\..*/\1/p')
    [ -n "${ecm}" ] || { echo "No extra-cmake-modules version in freedesktop-sdk ${fdsdk}" >&2; exit 1; }
    sed -i "s/^  track: v6\..*/  track: v${ecm}.*/" elements/fdms/deps/kimageformats.bst
    mapfile -t elements < <(find elements/fdms -name '*.bst' | sort | grep -vE "${not_elements}" |
        xargs grep -l '^[[:space:]]*track:' | sed 's|^elements/||')
    echo "Tracking ${#elements[@]} elements"
    bst source track "${elements[@]}"
    "${scripts}/commit-updates.py"
    ;;
gnome-build-meta)
    "${scripts}/update-gnome-build-meta.sh"
    ;;
kernel)
    msg=$(utils/bump-cachyos.py)
    commit "${msg}" elements/fdms/kernel files/fdms/kernel patches/gnome-build-meta
    ;;
sunshine)
    msg=$(utils/bump-sunshine.py)
    commit "${msg}" elements/fdms/sysext/sunshine
    # its libraries follow their own releases
    bst source track fdms/sysext/sunshine/miniupnpc.bst fdms/sysext/sunshine/nlohmann-json.bst
    "${scripts}/commit-updates.py"
    ;;
releases)
    for name in coolercontrold maple-mono ghostty; do
        msg=$(utils/bump-release.py "${name}")
        commit "${msg}" elements/fdms
    done
    ;;
cuda)
    msg=$(utils/bump-release.py cuda)
    commit "${msg}" elements/fdms/sysext/sunshine/cuda.bst
    ;;
zirconium)
    "${scripts}/report-upstreams.sh"
    ;;
*)
    echo "Unknown group: ${group}" >&2
    exit 1
    ;;
esac
