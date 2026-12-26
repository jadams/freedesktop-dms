kind: script

build-depends:
- gnome-build-meta.bst:gnomeos/save-perms.bst
- freedesktop-sdk.bst:components/fakecap.bst
- freedesktop-sdk.bst:components/jq.bst
- freedesktop-sdk.bst:vm/prepare-image.bst
- gnome-build-meta.bst:gnomeos/make-layer.bst
- gnome-build-meta.bst:gnomeos/usr/initial-scripts.bst
- fdms/sysext/sunshine/initial-scripts.bst
- filename: gnome-build-meta.bst:gnomeos/usr/filesystem.bst
  config:
    location: '/sysroot'
- filename: fdms/sysext/sunshine/filesystem.bst
  config:
    location: '/sysroot-sunshine'

variables:
  sysroot-seed: df2427db-01ec-4c99-96b1-be3edb3cd9f6
  install-root: /output

environment:
  LD_PRELOAD: /usr/libexec/fakecap/fakecap.so
  FAKECAP_DB: '/fakecap'

config:
  commands:
  - |
    # /usr's os-release.bst files, which filesystem.bst leaves out so that
    # it stays the same across versions: one /usr has and the extension
    # lacks, or has differently, would end up in the layer
    for f in usr/lib/os-release etc/os-release etc/issue etc/issue.net; do
      mkdir -p "$(dirname "/sysroot-sunshine/$f")"
      cp -af "/sysroot/$f" "/sysroot-sunshine/$f"
    done
  - mkdir /fakecap
  - |
    prepare-image.sh \
       --sysroot /sysroot \
       --initscripts /etc/fdsdk/initial_scripts \
       --seed "%{sysroot-seed}" \
       --noroot --noboot --nodepmod >/dev/null

  - |
    prepare-image.sh \
       --sysroot /sysroot-sunshine \
       --initscripts /etc/fdsdk/initial_scripts-sunshine \
       --seed "%{sysroot-seed}" \
       --noroot --noboot --nodepmod >/dev/null

  - |
    . /sysroot/usr/lib/os-release
    mkdir -p /sysroot-sunshine/usr/lib/extension-release.d
    cat <<EOF >/sysroot-sunshine/usr/lib/extension-release.d/extension-release.sunshine_%{image-version}
    ID="${ID}"
    VERSION_ID="${VERSION_ID}"
    SYSEXT_LEVEL="%{image-version}"
    GNOMEOS_COMMIT="%{commit}"
    GNOMEOS_COMMIT_DATE="%{commit-date-pretty}"
    GNOMEOS_COMMITS_URL="${GNOMEOS_COMMITS_URL}"
    EOF

  - |
    mkdir -p /output

  - |
    make-layer sysroot/usr sysroot-sunshine/usr /output/usr

  - |
    make-layer sysroot/etc sysroot-sunshine/etc /output/etc

  - mkdir -p /output/usr/lib/tmpfiles.d/
  - save-perms.py /output /output/usr/lib/tmpfiles.d/gnomeos-initial-sunshine.conf /usr /etc
