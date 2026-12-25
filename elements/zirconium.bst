kind: junction

# zirconium (github.com/zirconium-dev/zirconium-hawaii): niri, DankMaterialShell,
# dux-qt-runtime, their Qt 6 stack and the rest of the desktop come from here as
# zirconium packages and tests them; elements/fdms/desktop.bst picks them.
# zirconium builds on the same gnome-build-meta branch and freedesktop-sdk as
# we do; its junctions to them are replaced with ours so everything is built
# once. The "upstreams" update group moves the ref to its newest commit.
# patches/zirconium/: niri may render in software in VMs, and stops sending
# frame callbacks while monitors are off (a backport from niri main; it leaked
# GPU memory until OOM), both from patches/niri-fdms inside zirconium; DMS
# (dux-shell) gets a systemd-sysupdate backend for its updater.
sources:
- kind: git_repo
  url: github:zirconium-dev/zirconium-hawaii.git
  track: testing
  ref: ac74cc71d3b4755b092b1f19fc1e04339735ef85
- kind: patch_queue
  path: patches/zirconium

config:
  options:
    arch: '%{arch}'
    recc: passthrough

  overrides:
    gnome-build-meta.bst: gnome-build-meta.bst
    freedesktop-sdk.bst: freedesktop-sdk.bst
    freedesktop-sdk-extra.bst: freedesktop-sdk-extra.bst
