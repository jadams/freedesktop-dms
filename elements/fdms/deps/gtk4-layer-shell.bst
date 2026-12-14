kind: meson

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/meson.bst

depends:
- gnome-build-meta.bst:sdk/gtk.bst
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

sources:
- kind: git_repo
  url: github:wmww/gtk4-layer-shell.git
  track: v*.*.*
  ref: v1.3.0-0-g1c963c51514581c41b9bdae08cdf69171265cdda

variables:
  meson-local: >-
    -Dexamples=false
    -Dintrospection=false
    -Dvapi=false
