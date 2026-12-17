#!/bin/bash
# freedesktop-dms: publish update-images/ to the S3-compatible bucket that
# sysupdate-url (project.conf) points at: Oracle Object Storage, or our own
# server (utils/sysupdate-server). Adapted from GNOME's
# .gitlab-ci/scripts/publish-sysupdate-to-s3.sh, plus pruning so the bucket
# stays small (Oracle's free tier is 20 GB).
#
# Each version uploads its own SHA256SUMS.version.<version>. The published
# SHA256SUMS is the concatenation of the newest KEEP_VERSIONS of those, signed
# with the distribution key (overlay/gnome-build-meta/files/boot-keys/private-key). Files that belong
# only to older versions are deleted after the new SHA256SUMS is live.
#
# Delta downloads (fdms-update, files/fdms/update): the /usr image is
# compressed one zstd frame per desync chunk, with a seek table
# (seekable-zstd.py), so clients fetch just the chunks they lack from the
# .raw.zst with range requests. SHA256SUMS also lists the uncompressed image
# under its name with .erofs for .raw (only its hash; the file itself is never
# uploaded) and its chunk index (.erofs.caibx). Nothing else is uploaded for
# deltas, and nothing needs pruning beyond the versions' own files.
set -euo pipefail

: "${IMAGE_VERSION:?}" "${S3_ENDPOINT:?}" "${S3_BUCKET:?}" "${S3_PREFIX:?}"
keep="${KEEP_VERSIONS:-2}"
dest="s3://${S3_BUCKET}/${S3_PREFIX%/}/"
scripts="$(cd "$(dirname "$0")" && pwd)"
s3() { aws --endpoint-url "${S3_ENDPOINT}" s3 "$@"; }

cd update-images
usr=(usr-*.raw)
[ "${#usr[@]}" -eq 1 ] && [ -f "${usr[0]}" ] || { echo "expected one usr-*.raw" >&2; exit 1; }
erofs="${usr[0]%.raw}.erofs"
desync make "${erofs}.caibx" "${usr[0]}"
erofs_sum="$(sha256sum < "${usr[0]}" | cut -c1-64)"
python3 "${scripts}/seekable-zstd.py" "${usr[0]}" "${erofs}.caibx" "${usr[0]}.zst"
rm "${usr[0]}"

zstd --rm -q -T0 ./*.raw
rm -f SHA256SUMS
sha256sum -- * > "SHA256SUMS.version.${IMAGE_VERSION}"
echo "${erofs_sum}  ${erofs}" >> "SHA256SUMS.version.${IMAGE_VERSION}"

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

# Prune files of versions that dropped out of SHA256SUMS.
awk '{print $2}' "${work}/SHA256SUMS" | sed 's/^\*//' | sort -u > "${work}/live"
for v in "${versions[@]}"; do
    if grep -qxF "${v}" <<< "$(printf '%s\n' "${kept[@]}")"; then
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
