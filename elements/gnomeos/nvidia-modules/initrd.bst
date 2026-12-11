# freedesktop-dms: extra initrd with the prebuilt nvidia-open modules and
# firmware, loaded by the NVIDIA boot entry for early KMS.
# (GNOME OS passes the nvidia-modules sysext to the initrd through the UKI
# extra.d directory, which does not exist with Type #1 entries.)
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- freedesktop-sdk.bst:components/cpio.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/zstd.bst
- filename: gnomeos/initramfs/signed-nvidia-modules.bst
  strict: true
  config:
    location: /nvidia

variables:
  strip-binaries: ''

config:
  build-commands:
  - |
    (
      cd /nvidia
      find . -print0 | sort -z | cpio --reproducible --null -H newc -o --quiet | zstd ${ZSTDFLAGS} > %{build-root}/nvidia-initrd.img
    )

  install-commands:
  - |
    install -Dm644 nvidia-initrd.img "%{install-root}/nvidia-initrd.img"
