kind: manual

build-depends:
- gnome-build-meta.bst:gnomeos/save-perms.bst
- freedesktop-sdk.bst:components/fakecap.bst
- freedesktop-sdk.bst:components/erofs-utils.bst
- freedesktop-sdk.bst:components/jq.bst
- freedesktop-sdk.bst:components/systemd.bst
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- filename: fdms/sysext/coolercontrol/layer.bst
  config:
    location: '/sysroot'

sources:
- kind: local
  path: overlay/gnome-build-meta/files/boot-keys/SYSEXT.key
- kind: local
  path: overlay/gnome-build-meta/files/boot-keys/SYSEXT.crt

variables:
  repart-seed: 9a799e97-5ccf-4648-ac30-e02f2e35df0b
  strip-binaries: ''

environment:
  EROFS_OPTIONS: -z zstd --all-time -T %{filesystem-time} -E fragments,fragdedupe=inode
  EROFS_WORKERS: --workers=%{max-jobs}
  LD_PRELOAD: /usr/libexec/fakecap/fakecap.so
  FAKECAP_DB: '%{build-root}/fakecap'

environment-nocache:
- EROFS_WORKERS

config:
  build-commands:
  - mkdir fakecap
  - cp -a /sysroot sysroot
  - systemd-tmpfiles --root=sysroot --create gnomeos-initial-coolercontrol.conf

  - |
    mkdir -p tmp

  - |
    TMPDIR='%{build-root}/tmp' \
    SYSTEMD_LOG_LEVEL=debug \
    SYSTEMD_REPART_MKFS_OPTIONS_EROFS="${EROFS_OPTIONS} ${EROFS_WORKERS}" \
      systemd-repart \
        --empty=create \
        --make-ddi=sysext \
        --size=auto \
        --dry-run=no \
        --discard=no \
        --offline=true \
        --no-pager \
        --private-key=SYSEXT.key \
        --certificate=SYSEXT.crt \
        --seed %{repart-seed} \
        --copy-source=sysroot \
        coolercontrol-%{systemd-arch}_%{image-version}.raw

  install-commands:
  - |
    mv coolercontrol-%{systemd-arch}_%{image-version}.raw %{install-root}
