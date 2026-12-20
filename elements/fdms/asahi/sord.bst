kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- fdms/asahi/zix.bst
- fdms/asahi/serd.bst

variables:
  meson-local: >-
    -Dbindings_cpp=disabled
    -Ddocs=disabled
    -Dman=disabled
    -Dtests=disabled
    -Dtools=disabled

sources:
- kind: git_repo
  url: gitlab:drobilla/sord.git
  track: v*
  ref: v0.16.22-0-g5ab719fdae9b6db1204974f749dc64e62d2029af
