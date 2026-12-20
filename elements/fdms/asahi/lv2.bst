kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  meson-local: >-
    -Ddocs=disabled
    -Dplugins=disabled
    -Dtests=disabled

sources:
- kind: git_repo
  url: gitlab:lv2/lv2.git
  track: v*
  ref: v1.18.10-0-g0bcde338db1c63bbc503b4d1f6d7b55ed43154af
