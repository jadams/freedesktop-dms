kind: junction

# freedesktop-dms is built on GNOME OS (gnome-build-meta). Everything we
# change in it is in patches/gnome-build-meta/ (one patch per change) and in
# the overrides below; everything we add is in elements/fdms/.
sources:
- kind: git_repo
  url: gnome:gnome-build-meta.git
  track: gnome-51
  ref: 51.2-2-g8e34f984977d9dc8843b407649ea6dcc8b881c3c
- kind: patch_queue
  path: patches/gnome-build-meta
# Files that are not ours to patch: the signing keys (generated locally or
# imported in CI, never committed) with their tooling, and the image version
# that CI writes for each build.
- kind: local
  path: overlay/gnome-build-meta

config:
  options:
    arch: '%{arch}'
    # GNOME's remote execution service is not available to us
    recc: passthrough

  overrides:
    # Our freedesktop-sdk junction carries the CachyOS kernel override; both
    # projects must use the same one.
    freedesktop-sdk.bst: freedesktop-sdk.bst
    freedesktop-sdk-extra.bst: freedesktop-sdk-extra.bst
    # The package set of the image (niri + DankMaterialShell instead of GNOME)
    gnomeos-deps/deps.bst: fdms/deps.bst
    # Contents of the optional extensions (patches 0008 and 0009)
    gnomeos-deps/coolercontrol.bst: fdms/sysext/coolercontrol.bst
    gnomeos-deps/sunshine.bst: fdms/sysext/sunshine.bst
    # Our OS logo and boot splash logo
    gnomeos-deps/plymouth-gnome-theme.bst: fdms/branding.bst
