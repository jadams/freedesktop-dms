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
  ref: stable-20261215-72-g2be7a67b24803d1f8292a791c3376d9c78d23df9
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
