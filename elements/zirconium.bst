kind: junction

# zirconium (github.com/zirconium-dev/zirconium-hawaii): niri, DankMaterialShell,
# quickshell, their Qt 6 stack and the rest of the desktop come from here as
# zirconium packages and tests them; elements/fdms/desktop.bst picks them.
# zirconium builds on the same gnome-build-meta branch and freedesktop-sdk as
# we do; its junctions to them are replaced with ours so everything is built
# once. The "upstreams" update group moves the ref to its newest commit.
sources:
- kind: git_repo
  url: github:zirconium-dev/zirconium-hawaii.git
  track: testing
  ref: e8ef245e7128d9fe6f252d4edc75d082106a63c8

config:
  options:
    arch: '%{arch}'
    recc: passthrough

  overrides:
    gnome-build-meta.bst: gnome-build-meta.bst
    freedesktop-sdk.bst: freedesktop-sdk.bst
    freedesktop-sdk-extra.bst: freedesktop-sdk-extra.bst
    # niri with our patch for software rendering in VMs (see the element)
    desktop/niri.bst: fdms/desktop/niri.bst
