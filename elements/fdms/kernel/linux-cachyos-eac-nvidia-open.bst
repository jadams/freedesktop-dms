# Prebuilt NVIDIA open kernel modules for linux-cachyos-eac.
# They are signed with the kernel's built-in module key, so this is the only
# way to get NVIDIA kmods onto this kernel. Must match nvidia-drivers.bst
# userspace version exactly (620.85.02).
kind: manual

sources:
- kind: remote
  url: cachyos:linux-cachyos-eac-nvidia-open-7.3.8-1-x86_64.pkg.tar.zst
  ref: 3d4c30df1587c5ed107f5871fe7119ee5b7031e40cc47c8755b085098f252719
  directory: pkg-nvidia-open

build-depends:
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/tar.bst
- freedesktop-sdk.bst:components/zstd.bst
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

variables:
  kernel-version: 7.3.8-1-cachyos-eac
  strip-binaries: ''
  compress-debug-sections: ''

environment:
  TAR_OPTIONS: >-
    --no-same-owner

config:
  install-commands:
  - |
    zstd -dc pkg-nvidia-open/*.pkg.tar.zst | tar -x -C "%{install-root}" \
      --exclude=.BUILDINFO --exclude=.MTREE --exclude=.PKGINFO --exclude=.INSTALL
    test -f '%{install-root}%{indep-libdir}/modules/%{kernel-version}/extramodules/nvidia.ko.zst'
    # Only keep the modules; licenses etc. come from nvidia-drivers.bst
    find '%{install-root}' -mindepth 1 -maxdepth 1 ! -name usr -exec rm -rf {} +
    find '%{install-root}/usr' -mindepth 1 -maxdepth 1 ! -name lib -exec rm -rf {} +
