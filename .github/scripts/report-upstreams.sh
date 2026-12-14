#!/bin/bash
# The "zirconium" group of update.sh: report what the projects our elements
# were ported from changed in them, since those are often build fixes worth
# taking. Nothing is updated automatically (the elements follow the software's
# own upstreams through the "elements" group); for each project with relevant
# commits since the last report, an issue lists them.
#
# The last report's issue records the commit it went up to; the first report
# covers the last 35 days. Without gh (run locally) the report is printed.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
projects=(zirconium-dev/zirconium-hawaii projectbluefin/dakota)

# Our element names; generic ones (stacks every project has) would only match noise
mapfile -t names < <(find elements/fdms -name '*.bst' -exec basename {} \; | sort -u | grep -vxE 'deps\.bst|desktop\.bst')

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
have_gh=false
command -v gh >/dev/null && [ -n "${GH_TOKEN:-}" ] && have_gh=true

for project in "${projects[@]}"; do
    repo="${work}/${project##*/}"
    git clone -q --filter=blob:none --no-checkout "https://github.com/${project}.git" "${repo}"
    head=$(git -C "${repo}" rev-parse HEAD)
    title="Upstream changes: ${project}"

    last=""
    if [ "${have_gh}" = true ]; then
        last=$(gh issue list --state all --search "in:title \"${title}\"" --limit 1 --json body --jq '.[0].body // ""' |
            sed -n 's/.*<!-- upstream-head: \([0-9a-f]\{40\}\) -->.*/\1/p')
    fi
    if [ "${last}" = "${head}" ]; then
        echo "${project}: nothing since the last report"
        continue
    fi
    range=("${head}" --since="35 days ago")
    [ -n "${last}" ] && range=("${last}..${head}")

    # Their files with our element names
    mapfile -t paths < <(git -C "${repo}" ls-tree -r --name-only "${head}" -- elements |
        awk -F/ 'NR == FNR { want[$0]; next } ($NF in want)' <(printf '%s\n' "${names[@]}") -)
    if [ "${#paths[@]}" -eq 0 ]; then
        continue
    fi
    git -C "${repo}" log --reverse --format='%H%x09%as%x09%s' "${range[@]}" -- "${paths[@]}" > "${work}/commits"
    if [ ! -s "${work}/commits" ]; then
        echo "${project}: no changes to the elements we ported"
        continue
    fi

    {
        echo "Commits to [${project}](https://github.com/${project}) that touch elements we also have"
        echo "(matched by file name)$([ -n "${last}" ] && echo " since ${last:0:9}" || echo " in the last 35 days")."
        echo "They are not applied automatically: take what fits, then close this issue."
        echo
        while IFS=$'\t' read -r sha date subject; do
            files=$(git -C "${repo}" diff-tree --no-commit-id --name-only -r "${sha}" -- "${paths[@]}" |
                sed 's|.*/||' | sort -u | tr '\n' ' ')
            echo "- [${sha:0:9}](https://github.com/${project}/commit/${sha}) ${date} ${subject} — \`${files% }\`"
        done < "${work}/commits"
        echo
        echo "<!-- upstream-head: ${head} -->"
    } > "${work}/report.md"

    if [ "${have_gh}" = true ]; then
        gh issue create --title "${title} ($(date -u +%Y-%m-%d))" --body-file "${work}/report.md"
    else
        echo "== ${title}"
        cat "${work}/report.md"
    fi
done
