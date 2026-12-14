#!/bin/bash
# freedesktop-dms: applied last, after cachyos-config.sh and fdsdk-config.sh.
set -eu

# Modules are signed (and zstd-compressed) afterwards by
# gnomeos/initramfs/signed-modules.bst, which expects plain .ko files.
scripts/config -d MODULE_COMPRESS -d MODULE_COMPRESS_ALL

# CachyOS sets "cachyos". systemd keeps a kernel hostname that is already set
# instead of applying DEFAULT_HOSTNAME from os-release.
scripts/config --set-str DEFAULT_HOSTNAME "(none)"

# CachyOS packaging has no use for these in an image build
scripts/config --set-str LOCALVERSION ""
scripts/config -d LOCALVERSION_AUTO

# fdsdk-config.sh enables DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT, but CachyOS's
# DWARF5 wins that choice unless it is turned off (Clang's default is DWARF 5).
scripts/config -d DEBUG_INFO_DWARF5 -d DEBUG_INFO_DWARF4

# Same for squashfs: CachyOS picks the decompressor per mount, fdsdk-config.sh
# wants the per-CPU one compiled in.
scripts/config -d SQUASHFS_CHOICE_DECOMP_BY_MOUNT

# fdsdk-config.sh wants CRYPTO_ARC4 (iwd uses it through AF_ALG), which
# CachyOS hides behind this.
scripts/config -e CRYPTO_USER_API_ENABLE_OBSOLETE

# LSM order: CachyOS's list ("landlock,lockdown,yama,integrity,bpf") with
# AppArmor added before bpf. security=apparmor (apparmor.addon.efi) would
# otherwise append it after bpf, and audit_log_subj_ctx() asks the first
# lsmprop_to_secctx hook in LSM order: the BPF LSM's default stub returns
# -EOPNOTSUPP and auditd cannot enable auditing.
# Do not copy freedesktop-sdk's list: CachyOS builds LoadPin with
# SECURITY_LOADPIN_ENFORCE (plus IPE, SafeSetID), which that list would
# activate, and LoadPin then refuses modules from /usr.
scripts/config --set-str LSM "landlock,lockdown,yama,integrity,apparmor,bpf"

# AES-NI built in rather than a module: the initramfs has crypto/ but not
# arch/x86/crypto/, so at unlock dm-crypt would set up the encrypted root with
# the generic AES code and keep it for the life of the mapping (several times
# slower disk I/O). Built in, the accelerated AES-XTS (AES-NI, VAES/AVX-512)
# is there from the start. (From projectbluefin/dakota, which adds the module
# to its initramfs instead.)
scripts/config -e CRYPTO_AES_NI_INTEL
