#!/bin/bash
# Make the key files gnome-build-meta's gnome-51 branch reads from our keys
# (copies and a bundle; nothing is generated). Run after the keys are in
# overlay/gnome-build-meta/files/boot-keys (CI: build.yml, "Signing keys").
#
# Our keys were made with gnome-build-meta master's Makefile, which renamed
# some of them; gnome-51 also trusts sysext signatures through the kernel's
# built-in keyring rather than enrolling SYSEXT.crt at boot:
#   tpm2-pcr-*        the key installed systems enroll (master's system key)
#   fstab-tpm2-pcr-*  the fstab key (master's legacy-fstab key)
#   modules/linux-module-cert.crt  module and sysext certificates
# Prints the files it wrote.
set -euo pipefail
cd "$(dirname "$0")/../overlay/gnome-build-meta/files/boot-keys"
for kind in private public; do
    cp "system-tpm2-pcr-${kind}.pem" "tpm2-pcr-${kind}.pem"
    cp "legacy-fstab-tpm2-pcr-${kind}.pem" "fstab-tpm2-pcr-${kind}.pem"
    echo "tpm2-pcr-${kind}.pem"
    echo "fstab-tpm2-pcr-${kind}.pem"
done
cat MODULES.crt SYSEXT.crt > modules/linux-module-cert.crt
echo modules/linux-module-cert.crt
