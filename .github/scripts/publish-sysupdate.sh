#!/bin/bash
# freedesktop-dms: publish update-images/ to the S3-compatible bucket that
# sysupdate-url (project.conf) points at, on our own server
# (utils/sysupdate-server). Adapted from GNOME's
# .gitlab-ci/scripts/publish-sysupdate-to-s3.sh, plus pruning of old
# versions.
#
# Each version uploads its own SHA256SUMS.version.<version>. The published
# SHA256SUMS is the concatenation of the newest KEEP_VERSIONS of those, signed
# with the distribution key (overlay/gnome-build-meta/files/boot-keys/private-key). Files that belong
# only to older versions are deleted after the new SHA256SUMS is live.
#
# Delta downloads (fdms-update, files/fdms/update): each file of at least
# 16 MiB gets a desync chunk index, F.caibx (of F uncompressed), so clients
# rebuild it from their installed copy and fetch only the chunks they lack,
# with range requests. Images (.raw) are compressed one zstd frame per chunk
# with a seek table (seekable-zstd.py), still an ordinary .zst; SHA256SUMS
# also lists the uncompressed image's hash as F.plain (never uploaded). The
# kernel image and the verity data barely compress, so they stay as they are
# and the chunks are fetched from them directly.
set -euo pipefail

: "${IMAGE_VERSION:?}" "${S3_ENDPOINT:?}" "${S3_BUCKET:?}" "${S3_PREFIX:?}"
keep="${KEEP_VERSIONS:-2}"
dest="s3://${S3_BUCKET}/${S3_PREFIX%/}/"
scripts="$(cd "$(dirname "$0")" && pwd)"
s3() { aws --endpoint-url "${S3_ENDPOINT}" s3 "$@"; }
# Upload progress: a line every 30 seconds (aws-cli v2; older versions upload
# quietly)
if aws s3 cp help 2>/dev/null | grep -- --progress-multiline >/dev/null; then
    progress=(--progress-multiline --progress-frequency 30)
else
    progress=(--only-show-errors)
fi

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

cd update-images
shopt -s nullglob
plain=()
for f in *.raw *.efi *.verity; do
    [ "$(stat -c %s "${f}")" -ge $((16 << 20)) ] || continue
    desync make "${f}.caibx" "${f}"
    if [[ "${f}" == *.raw ]]; then
        plain+=("$(sha256sum < "${f}" | cut -c1-64)  ${f}.plain")
        python3 "${scripts}/seekable-zstd.py" "${f}" "${f}.caibx" "${f}.zst"
        rm "${f}"
    fi
done
raw=(*.raw)
[ "${#raw[@]}" -eq 0 ] || zstd --rm -q -T0 "${raw[@]}"
shopt -u nullglob
rm -f SHA256SUMS "SHA256SUMS.version.${IMAGE_VERSION}"
sha256sum -- * > "${work}/SHA256SUMS.version.${IMAGE_VERSION}"
[ "${#plain[@]}" -eq 0 ] || printf '%s\n' "${plain[@]}" >> "${work}/SHA256SUMS.version.${IMAGE_VERSION}"

# Images first, then this version's listing, then the combined SHA256SUMS, so
# an interrupted upload never leaves a version file pointing at missing images.
s3 cp --recursive "${progress[@]}" . "${dest}"
s3 cp --only-show-errors "${work}/SHA256SUMS.version.${IMAGE_VERSION}" "${dest}SHA256SUMS.version.${IMAGE_VERSION}"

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
if ! grep -qxF "${IMAGE_VERSION}" <<< "$(printf '%s\n' "${kept[@]}")"; then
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

# Prune files of versions that dropped out of SHA256SUMS (*.plain entries are
# synthetic hashes of uncompressed images and are never uploaded).
awk '{sub(/^\*/, "", $2); if ($2 !~ /\.plain$/) print $2}' "${work}/SHA256SUMS" | sort -u > "${work}/live"
for v in "${versions[@]}"; do
    if grep -qxF "${v}" <<< "$(printf '%s\n' "${kept[@]}")"; then
        continue
    fi
    echo "Pruning ${v}"
    awk '{sub(/^\*/, "", $2); if ($2 !~ /\.plain$/) print $2}' "${work}/SHA256SUMS.version.${v}" | sort -u |
        comm -23 - "${work}/live" |
        while read -r f; do
            s3 rm --only-show-errors "${dest}${f}"
        done
    s3 rm --only-show-errors "${dest}SHA256SUMS.version.${v}"
done

s3 ls --human-readable --summarize "${dest}"
