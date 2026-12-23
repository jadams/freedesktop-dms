kind: junction

# dakota (github.com/projectbluefin/dakota, Bluefin on GNOME OS): Ghostty and
# the Zig toolchain it is built with come from here. Like zirconium.bst, its
# gnome-build-meta and freedesktop-sdk junctions are replaced with ours. The
# "upstreams" update group moves the ref to its newest commit.
# patches/dakota/: gtk4-layer-shell with GObject introspection, which
# fdms-keyring-prompter needs (fdms/session.bst), and Ghostty without its
# Nautilus extension: xdg-terminal-exec's "Open in Terminal" opens the
# user's chosen terminal instead.
sources:
- kind: git_repo
  url: github:projectbluefin/dakota.git
  track: testing
  ref: stable-20261215-47-g570bae98f0ddae45a3f60955581df767a94c9a88
- kind: patch_queue
  path: patches/dakota

config:
  options:
    arch: '%{arch}'
    # like the rest of the image (gnome-build-meta builds for baseline x86-64)
    x86_64_v3: false

  overrides:
    gnome-build-meta.bst: gnome-build-meta.bst
    freedesktop-sdk.bst: freedesktop-sdk.bst
