# Asahi Linux U-Boot (apple_m1_defconfig) payload for Apple Silicon (aarch64).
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
    printf 'asahi-v2026.07-3\n' > "%{install-root}%{indep-libdir}/asahi-boot/u-boot.version"

sources:
- kind: git_repo
  url: github:AsahiLinux/u-boot.git
  track: asahi-v*
  ref: asahi-v2026.07-3-0-g77d126bcb0a969535381dd94f1fce2594a32b304
