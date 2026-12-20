kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/sndfile.bst
- fdms/asahi/zix.bst
- fdms/asahi/serd.bst
- fdms/asahi/sord.bst
- fdms/asahi/lv2.bst
- fdms/asahi/sratom.bst

variables:
  meson-local: >-
    -Dbindings_cpp=disabled
    -Dbindings_py=disabled
    -Ddefault_lv2_path=~/.lv2:/usr/local/lib/lv2:/usr/lib/lv2:%{libdir}/lv2
    -Ddocs=disabled
    -Dhtml=disabled
    -Dsinglehtml=disabled
    -Dtests=disabled
    -Dtools=enabled

sources:
- kind: git_repo
  url: gitlab:lv2/lilv.git
  track: v*
  ref: v0.28.0-0-g2feec6a15d3300db3ac0337bafb863308a03cab6
