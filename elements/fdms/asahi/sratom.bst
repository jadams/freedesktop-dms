kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- fdms/asahi/serd.bst
- fdms/asahi/sord.bst
- fdms/asahi/lv2.bst

variables:
  meson-local: >-
    -Ddocs=disabled
    -Dhtml=disabled
    -Dsinglehtml=disabled
    -Dtests=disabled

sources:
- kind: git_repo
  url: gitlab:lv2/sratom.git
  track: v*
  ref: v0.6.22-0-g68bd465f0de009d58ae39e89eb029c728e74751f
