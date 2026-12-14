#!/bin/bash
# After update.sh: push update/<group>, open or refresh its pull request and
# start build.yml on it. Groups listed in auto_merge are merged into main by
# that build when it succeeds; the rest wait for review.
set -euo pipefail
: "${GROUP:?}" "${BRANCH:?}"
auto_merge=" upstreams gnome-build-meta kernel elements sunshine releases cuda "

pr=$(gh pr list --head "${BRANCH}" --state open --json number --jq '.[0].number // empty')
count=$(git rev-list --count origin/main..HEAD)
if [ "${count}" -eq 0 ]; then
    echo "Nothing to update"
    if [ -n "${pr}" ]; then
        gh pr close "${pr}" --delete-branch --comment "Superseded: main has everything this updated."
    fi
    exit 0
fi

git push --force origin "HEAD:refs/heads/${BRANCH}"

merge=false
[[ "${auto_merge}" == *" ${GROUP} "* ]] && merge=true
# Something the scripts could not do waits for a person, whatever the group
[ -s "${UPDATE_NOTES:-}" ] && merge=false
{
    echo "Automatic update of the **${GROUP}** group (.github/workflows/update.yml)."
    echo
    git log --reverse --format='- %s' origin/main..HEAD
    echo
    if [ -s "${UPDATE_NOTES:-}" ]; then
        cat "${UPDATE_NOTES}"
        echo
    fi
    if [ "${merge}" = true ]; then
        echo "build.yml is building this branch and merges it into main if the images build."
    else
        echo "build.yml is building this branch; review and merge it by hand. Merging publishes it."
    fi
} > "${RUNNER_TEMP}/pr-body.md"

title="Update ${GROUP} (${count} change$([ "${count}" -eq 1 ] || echo s))"
if [ -n "${pr}" ]; then
    gh pr edit "${pr}" --title "${title}" --body-file "${RUNNER_TEMP}/pr-body.md"
else
    gh pr create --base main --head "${BRANCH}" --title "${title}" --body-file "${RUNNER_TEMP}/pr-body.md"
fi

gh workflow run build.yml --ref "${BRANCH}" -f merge="${merge}"
