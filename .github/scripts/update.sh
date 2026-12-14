#!/bin/bash
# Update one group of pinned sources and commit each change on HEAD.
#
#     .github/scripts/update.sh <group>
#
# Groups: upstreams, elements, gnome-build-meta, kernel, sunshine, releases,
# cuda. Run by .github/workflows/update.yml; also works locally with
# `bst` on PATH. Notes for a person (things a script could not do) are
# appended to $UPDATE_NOTES, which open-update-pr.sh adds to the pull request.
# See README.md, "Keeping up to date".
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
scripts=.github/scripts
group=${1:?group}
export UPDATE_NOTES="${UPDATE_NOTES:-/dev/stderr}"

# Elements that a group other than "elements" keeps up to date, because a
# plain `bst source track` cannot (stable releases only, generated elements,
# versions that must move together).
not_elements='^elements/fdms/(kernel/|sysext/)|^elements/fdms/desktop/niri\.bst$'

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
upstreams)
    # zirconium and dakota (elements/zirconium.bst, elements/dakota.bst): their
    # newest commit, and our niri generated from zirconium's
    for junction in zirconium dakota; do
        old=$(sed -n 's/^  ref: //p' "elements/${junction}.bst")
        bst source track "${junction}.bst"
        new=$(sed -n 's/^  ref: //p' "elements/${junction}.bst")
        # refs are a commit or, where the project has tags, git describe of it
        old=${old##*-g} new=${new##*-g}
        if [ "${new}" = "${old}" ]; then
            git checkout -- "elements/${junction}.bst"
            continue
        fi
        paths=("elements/${junction}.bst")
        if [ "${junction}" = zirconium ]; then
            utils/sync-niri.py >/dev/null
            paths+=(elements/fdms/desktop/niri.bst)
        fi
        url=$(sed -n 's|^  url: github:\(.*\)\.git$|\1|p' "elements/${junction}.bst")
        count=$(curl -fsSL "https://api.github.com/repos/${url}/compare/${old}...${new}" | jq .total_commits) || count="?"
        commit "${junction}: ${old:0:9} → ${new:0:9} (${count} commits)" "${paths[@]}"
    done
    ;;
elements)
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
    msg=$(utils/bump-release.py coolercontrold)
    commit "${msg}" elements/fdms/sysext
    ;;
cuda)
    msg=$(utils/bump-release.py cuda)
    commit "${msg}" elements/fdms/sysext/sunshine/cuda.bst
    ;;
*)
    echo "Unknown group: ${group}" >&2
    exit 1
    ;;
esac
