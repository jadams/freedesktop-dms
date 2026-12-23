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
    # (elements/freedesktop-sdk.bst): CachyOS on x86_64, Aurora (16K pages,
    # its GPU driver and Mesa, DCP) on aarch64 for Apple Silicon.
    (?):
    - arch == "x86_64":
        freedesktop-sdk.bst:components/linux.bst: fdms/kernel/linux-cachyos.bst
    - arch == "aarch64":
        freedesktop-sdk.bst:components/linux.bst: fdms/kernel/linux-aurora.bst
        freedesktop-sdk.bst:extensions/mesa/mesa.bst: fdms/asahi/mesa.bst
        freedesktop-sdk.bst:extensions/mesa/mesa-extra.bst: fdms/asahi/mesa-extra.bst
        freedesktop-sdk.bst:components/pipewire-daemon.bst: fdms/asahi/pipewire-daemon.bst
    # gnome-build-meta has its own iio-sensor-proxy; zirconium's iio-niri
    # depends on freedesktop-sdk's, and the image must have only one
    freedesktop-sdk.bst:components/iio-sensor-proxy.bst: gnome-build-meta.bst:gnomeos-deps/iio-sensor-proxy.bst
    # Our packages in the image's package set (niri + DankMaterialShell
    # instead of GNOME: patch 0014)
    gnomeos-deps/fdms.bst: fdms/deps.bst
    # Contents of the optional extensions (patches 0008 and 0009)
    gnomeos-deps/coolercontrol.bst: fdms/sysext/coolercontrol.bst
    gnomeos-deps/sunshine.bst: fdms/sysext/sunshine.bst
    # Our OS logo and boot logo
    gnomeos-deps/plymouth-gnome-theme.bst: fdms/branding.bst
