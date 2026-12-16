kind: junction

# dakota (github.com/projectbluefin/dakota, Bluefin on GNOME OS): Ghostty and
# the Zig toolchain it is built with come from here. Like zirconium.bst, its
# gnome-build-meta and freedesktop-sdk junctions are replaced with ours. The
# "upstreams" update group moves the ref to its newest commit.
sources:
- kind: git_repo
  url: github:projectbluefin/dakota.git
  track: testing
  ref: stable-20261210-13-g6fa94a3d92def77aed4399b71bed0a1d50131c0c

config:
  options:
    arch: '%{arch}'
    # like the rest of the image (gnome-build-meta builds for baseline x86-64)
    x86_64_v3: false

  overrides:
    gnome-build-meta.bst: gnome-build-meta.bst
    freedesktop-sdk.bst: freedesktop-sdk.bst
    # with GObject introspection, for fdms-keyring-prompter
    bluefin/gtk4-layer-shell.bst: fdms/desktop/gtk4-layer-shell.bst
