kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  meson-local: >-
    -Dbenchmarks=disabled
    -Ddocs=disabled
    -Dhtml=disabled
    -Dsinglehtml=disabled
    -Dtests=disabled
    -Dtests_cpp=disabled

sources:
- kind: git_repo
  url: gitlab:drobilla/zix.git
  track: v*
  ref: v0.8.2-0-g96163e9e071548df1bc2fb3b373c573246e9c5f7
