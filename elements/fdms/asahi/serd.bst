kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  meson-local: >-
    -Ddocs=disabled
    -Dhtml=disabled
    -Dman=disabled
    -Dman_html=disabled
    -Dsinglehtml=disabled
    -Dtests=disabled
    -Dtools=disabled

sources:
- kind: git_repo
  url: gitlab:drobilla/serd.git
  track: v*
  ref: v0.32.10-0-g849b9ecd8d6c87da79f14e2630daa084002d7555
