#!/bin/bash
# freedesktop-dms: publish update-images/ to the S3-compatible bucket that
# sysupdate-url (project.conf) points at. Adapted from GNOME's
# .gitlab-ci/scripts/publish-sysupdate-to-s3.sh, plus pruning so the bucket
# stays inside Oracle's 20 GB free tier.
#
# Each version uploads its own SHA256SUMS.version.<version>. The published
# SHA256SUMS is the concatenation of the newest KEEP_VERSIONS of those, signed
# with the distribution key (overlay/gnome-build-meta/files/boot-keys/private-key). Files that belong
# only to older versions are deleted after the new SHA256SUMS is live.
set -euo pipefail

: "${IMAGE_VERSION:?}" "${S3_ENDPOINT:?}" "${S3_BUCKET:?}" "${S3_PREFIX:?}"
keep="${KEEP_VERSIONS:-2}"
dest="s3://${S3_BUCKET}/${S3_PREFIX%/}/"
s3() { aws --endpoint-url "${S3_ENDPOINT}" s3 "$@"; }

cd update-images
zstd --rm -q -T0 ./*.raw
rm -f SHA256SUMS
sha256sum -- * > "SHA256SUMS.version.${IMAGE_VERSION}"

# Images first; SHA256SUMS last so clients never see a listing whose files
# are not uploaded yet.
s3 cp --recursive --only-show-errors . "${dest}"

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
s3 cp --recursive --only-show-errors "${dest}" "${work}/" \
    --exclude "*" --include "SHA256SUMS.version.*"

mapfile -t versions < <(cd "${work}" && ls SHA256SUMS.version.* | sed 's/^SHA256SUMS\.version\.//' | sort -V)
# "${versions[@]: -n}" expands to nothing when there are fewer than n
if (( ${#versions[@]} > keep )); then
    kept=("${versions[@]: -${keep}}")
else
    kept=("${versions[@]}")
fi
echo "Versions in bucket: ${versions[*]}"
echo "Keeping: ${kept[*]}"
# Never publish (or prune for) a listing without the version just uploaded
if ! printf '%s\n' "${kept[@]}" | grep -qxF "${IMAGE_VERSION}"; then
    echo "${IMAGE_VERSION} is not among the kept versions; not publishing" >&2
    exit 1
fi

: > "${work}/SHA256SUMS"
for v in "${kept[@]}"; do
    cat "${work}/SHA256SUMS.version.${v}" >> "${work}/SHA256SUMS"
done
gpg --homedir="${GITHUB_WORKSPACE:-$PWD/..}/overlay/gnome-build-meta/files/boot-keys/private-key" --batch --yes \
    --output "${work}/SHA256SUMS.gpg" --detach-sig "${work}/SHA256SUMS"

for f in SHA256SUMS SHA256SUMS.gpg; do
    s3 cp --only-show-errors --cache-control max-age=300 "${work}/${f}" "${dest}${f}"
done

# Prune files of versions that dropped out of SHA256SUMS.
awk '{print $2}' "${work}/SHA256SUMS" | sed 's/^\*//' | sort -u > "${work}/live"
for v in "${versions[@]}"; do
    if printf '%s\n' "${kept[@]}" | grep -qxF "${v}"; then
        continue
    fi
    echo "Pruning ${v}"
    awk '{print $2}' "${work}/SHA256SUMS.version.${v}" | sed 's/^\*//' | sort -u |
        comm -23 - "${work}/live" |
        while read -r f; do
            s3 rm --only-show-errors "${dest}${f}"
        done
    s3 rm --only-show-errors "${dest}SHA256SUMS.version.${v}"
done

s3 ls --human-readable --summarize "${dest}"
