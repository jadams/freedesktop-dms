# freedesktop-dms: niri (while its libdisplay-info-sys is 0.3) needs
# libdisplay-info 0.3, but freedesktop-sdk 26.08 ships 0.4; zirconium reverts
# it in its freedesktop-sdk, which ours replaces. A static copy in a private
# prefix is linked into niri instead (utils/sync-niri.py adds it), so nothing
# else is rebuilt. Build-only: nothing from this element is in the image.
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
