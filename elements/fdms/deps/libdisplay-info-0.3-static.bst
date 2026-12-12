# freedesktop-dms: niri (libdisplay-info-sys 0.3) needs libdisplay-info 0.3,
# but freedesktop-sdk 26.08 ships 0.4. A static copy in a private prefix is
# linked into niri instead of patching (and rebuilding) the whole junction.
# Build-only: nothing from this element is shipped in the image.
kind: meson

sources:
- kind: git_repo
  url: freedesktop:emersion/libdisplay-info.git
  track: '0.3.*'
  ref: 0.3.0-0-g47a5590e9c4eb35d67651b8c05a55f1a48259329

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/meson.bst
- freedesktop-sdk.bst:components/hwdata.bst

variables:
  prefix: /opt/libdisplay-info-0.3
  lib: lib
  meson-local: >-
    -Ddefault_library=static
    -Db_staticpic=true
