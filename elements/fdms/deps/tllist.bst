kind: meson

sources:
- kind: git_repo
  url: codeberg:dnkl/tllist.git
  track: "*"
  ref: 1.1.0-0-g8dcb0725c73eee9e350f41a921faf0bcd2ab9920

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/meson.bst

runtime-depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
