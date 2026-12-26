# freedesktop-dms: sysupdate image bundle. Replaces
# gnome-build-meta.bst:gnomeos/update-images.bst so optional extensions
# (coolercontrol, sunshine) and omitting devel/debug require no patches to
# gnome-build-meta.
kind: script

build-depends:
- filename: gnome-build-meta.bst:gnomeos/update-images-user-only.bst
  strict: true
  config:
    location: "%{install-root}"
- filename: gnome-build-meta.bst:gnomeos/snapd/image.bst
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
      - filename: gnome-build-meta.bst:gnomeos/nvidia-modules/image.bst
        strict: true
        config:
          location: "%{install-root}"
      - filename: gnome-build-meta.bst:gnomeos/nvidia-runtime/image.bst
        strict: true
        config:
          location: "%{install-root}"

config:
  commands:
  - |
    cd "%{install-root}"
    rm SHA256SUMS
    sha256sum * | tee SHA256SUMS
