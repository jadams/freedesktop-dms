# Prebuilt CachyOS EAC kernel (linux-cachyos-eac + linux-cachyos-eac-headers).
#
# This kernel is NOT rebuilt or re-signed:
#  * vmlinuz is Authenticode-signed by "CachyOS EAC Signing" (CA: cachyos-eac-ca),
#    and is booted as-is via a Type #1 BLS entry (see fdms/boot-entries.bst).
#  * CONFIG_MODULE_SIG_FORCE=y with a throwaway build-time key, so every
#    module must stay byte-identical to what CachyOS shipped.
#
# Bump with utils/bump-cachyos.sh. The kernel, headers, nvidia-open and the
# nvidia userspace (gnomeos-deps/nvidia-drivers.bst) MUST move in lockstep.
kind: manual

sources:
- kind: remote
  url: cachyos:linux-cachyos-eac-7.3.8-1-x86_64.pkg.tar.zst
  ref: f343e40de67f1f01df0cf0b6966980abaff3bb9db46adac9332f5203b279557f
  directory: pkg-kernel
- kind: remote
  url: cachyos:linux-cachyos-eac-headers-7.3.8-1-x86_64.pkg.tar.zst
  ref: 6e5b6d9557696b0265adb85d952d5f40bbd257aeaf3d7f96da9cb169b938801c
  directory: pkg-headers

build-depends:
- freedesktop-sdk.bst:components/kmod.bst
- freedesktop-sdk.bst:components/tar.bst
- freedesktop-sdk.bst:components/zstd.bst
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

variables:
  kernel-version: 7.3.8-1-cachyos-eac
  strip-binaries: ''
  # Prebuilt binaries: never touch them.
  compress-debug-sections: ''

environment:
  TAR_OPTIONS: >-
    --no-same-owner

config:
  install-commands:
  - |
    for pkg in pkg-kernel pkg-headers; do
      zstd -dc ${pkg}/*.pkg.tar.zst | tar -x -C "%{install-root}" \
        --exclude=.BUILDINFO --exclude=.MTREE --exclude=.PKGINFO --exclude=.INSTALL
    done

  - |
    kver="$(ls -1 '%{install-root}/usr/lib/modules')"
    test "${kver}" = '%{kernel-version}'
    test -f "%{install-root}/usr/lib/modules/${kver}/vmlinuz"

  - |
    depmod -b '%{install-root}/usr' '%{kernel-version}'

public:
  bst:
    split-rules:
      devel:
        (>):
        - '%{indep-libdir}/modules/%{kernel-version}/build'
        - '%{indep-libdir}/modules/%{kernel-version}/build/**'
        - '%{prefix}/src'
        - '%{prefix}/src/**'
