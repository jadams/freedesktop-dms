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
    # In gnome-build-meta's freedesktop-sdk, which is the one everything uses
    # (elements/freedesktop-sdk.bst): the CachyOS kernel, built from source,
    # instead of freedesktop-sdk's
    freedesktop-sdk.bst:components/linux.bst: fdms/kernel/linux-cachyos.bst
    # gnome-build-meta has its own iio-sensor-proxy; zirconium's iio-niri
    # depends on freedesktop-sdk's, and the image must have only one
    freedesktop-sdk.bst:components/iio-sensor-proxy.bst: gnome-build-meta.bst:gnomeos-deps/iio-sensor-proxy.bst
    # Replace GNOME Shell, GNOME apps and GNOME's Flatpak platform with our
    # package set so gnomeos-deps/deps.bst stays unpatched
    core/meta-gnome-core-shell.bst: fdms/deps.bst
    core/meta-gnome-core-apps.bst: fdms/empty.bst
    sdk-platform.bst: fdms/platform.bst
    gnomeos-deps/gnome-mimeapps.bst: fdms/empty.bst
    gnomeos-deps/ibus-anthy.bst: fdms/empty.bst
    gnomeos-deps/ibus-hangul.bst: fdms/empty.bst
    gnomeos-deps/ibus-libpinyin.bst: fdms/empty.bst
    gnomeos-deps/ibus-typing-booster.bst: fdms/empty.bst
    freedesktop-sdk-extra.bst:components/fish.bst: fdms/empty.bst
    freedesktop-sdk-extra.bst:components/words.bst: fdms/empty.bst
    incubator/meta-gnome-incubator-apps.bst: fdms/empty.bst
    gnomeos-deps/gnome-nightly-config.bst: fdms/empty.bst
    # Contents of the optional extensions (patches 0008 and 0009)
    gnomeos-deps/coolercontrol.bst: fdms/sysext/coolercontrol.bst
    gnomeos-deps/sunshine.bst: fdms/sysext/sunshine.bst
    # Our OS logo and boot logo
    gnomeos-deps/plymouth-gnome-theme.bst: fdms/branding.bst
