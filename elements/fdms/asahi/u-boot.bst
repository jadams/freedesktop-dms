# Aurora Silicon's U-Boot (apple_m1_defconfig) payload for Apple Silicon (aarch64).
# Installed to /usr/lib/asahi-boot/u-boot-nodtb.bin for update-m1n1.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:components/bc.bst
- freedesktop-sdk.bst:components/bison.bst
- freedesktop-sdk.bst:components/dtc.bst
- freedesktop-sdk.bst:components/flex.bst
- freedesktop-sdk.bst:components/gnutls.bst
- freedesktop-sdk.bst:components/openssl.bst
- freedesktop-sdk.bst:components/pkg-config.bst
- freedesktop-sdk.bst:components/python3.bst
- freedesktop-sdk.bst:components/python3-pyelftools.bst
- freedesktop-sdk.bst:components/python3-setuptools.bst
- freedesktop-sdk.bst:components/swig.bst
- freedesktop-sdk.bst:components/util-linux.bst

variables:
  strip-binaries: ''

config:
  configure-commands:
  - make apple_m1_defconfig

  build-commands:
  - make -j${JOBS} u-boot-nodtb.bin

  install-commands:
  - |
    install -Dm0644 u-boot-nodtb.bin "%{install-root}%{indep-libdir}/asahi-boot/u-boot-nodtb.bin"
    printf 'aurora-2026.07-beta3\n' > "%{install-root}%{indep-libdir}/asahi-boot/u-boot.version"

sources:
- kind: git_repo
  url: github:aurora-silicon/u-boot.git
  track: aurora-20*
  ref: aurora-2026.07-beta3-0-ge03891d1dcb80f94cd7c6f3c7221678547e7c1d2
