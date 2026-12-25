#!/bin/bash
# freedesktop-dms: generate this distro's own signing keys (if the local ones
# are still GNOME's public snakeoil keys) and pack everything CI needs into a
# single base64 blob for the FDMS_BOOT_KEYS GitHub Actions secret.
#
#   utils/export-ci-keys.sh > fdms-boot-keys.b64
#   # GitHub → Settings → Secrets and variables → Actions → New repository
#   # secret: name FDMS_BOOT_KEYS, value = contents of fdms-boot-keys.b64
#   shred -u fdms-boot-keys.b64
#
# The keys stay in overlay/gnome-build-meta/files/boot-keys (gitignored) so local builds sign with the
# same keys as CI. Back that directory up somewhere offline: losing it means
# installed systems can no longer verify updates.
set -euo pipefail

cd "$(dirname "$0")/../overlay/gnome-build-meta/files/boot-keys"

# sha256 of gnome-build-meta's public snakeoil DB certificate
SNAKEOIL_DB=cf869cc45ab538fccaf631981dfd6601d6ebb4ccffa44cc03b165dfb5235889e
is_snakeoil() { [ "$(sha256sum < DB.crt | cut -c1-64)" = "${SNAKEOIL_DB}" ]; }

if [ ! -f DB.crt ] || is_snakeoil; then
    echo "Generating new keys in overlay/gnome-build-meta/files/boot-keys (replacing snakeoil keys)" >&2
    make clean >/dev/null
    make generate-keys >&2
fi

if is_snakeoil; then
    echo "DB.crt is still the snakeoil key, refusing to export" >&2
    exit 1
fi

# List the canonical PEMs explicitly instead of ./*.pem so repeated runs do
# not sweep in the derived gnome-51 copies (tpm2-pcr-*.pem, fstab-tpm2-pcr-*.pem).
files=(
    ./*.key ./*.crt
    legacy-tpm2-pcr-private.pem legacy-tpm2-pcr-public.pem
    legacy-fstab-tpm2-pcr-private.pem legacy-fstab-tpm2-pcr-public.pem
    system-tpm2-pcr-private.pem system-tpm2-pcr-public.pem
    gnomeos-certificate.pem
    import-pubring.pgp
    modules/linux-module-cert.crt
    extra-db extra-kek
    private-key/pubring.kbx private-key/trustdb.gpg private-key/gpg.conf
    private-key/private-keys-v1.d
)
for f in "${files[@]}"; do
    [ -e "$f" ] || { echo "missing $f" >&2; exit 1; }
done

blob=$(tar --sort=name -cJf - "${files[@]}" | base64 -w0)
size=${#blob}
echo "FDMS_BOOT_KEYS is ${size} bytes (GitHub limit: 49152)" >&2
if [ "${size}" -ge 49152 ]; then
    echo "too large for a GitHub secret" >&2
    exit 1
fi

# After packing FDMS_BOOT_KEYS (CI runs gnome-51-keys.sh itself): write the
# names gnome-build-meta's gnome-51 branch reads for local builds.
../../../../utils/gnome-51-keys.sh >/dev/null

printf '%s\n' "${blob}"
