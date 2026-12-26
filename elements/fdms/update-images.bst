# freedesktop-dms: wraps gnome-build-meta's gnomeos/update-images.bst (with
# gnomeos/devel/image.bst overridden to fdms/empty.bst) and appends our
# optional sysexts (coolercontrol, sunshine), regenerating SHA256SUMS.
kind: script

build-depends:
- filename: gnome-build-meta.bst:gnomeos/update-images.bst
  strict: true
  config:
    location: "%{install-root}"
- filename: fdms/sysext/coolercontrol/image.bst
  strict: true
  config:
    location: "%{install-root}"
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

(?):
- arch in ["x86_64"]:
    build-depends:
      (>):
      - filename: fdms/sysext/sunshine/image.bst
        strict: true
        config:
          location: "%{install-root}"

config:
  commands:
  - |
    cd "%{install-root}"
    rm SHA256SUMS
    sha256sum * | tee SHA256SUMS
