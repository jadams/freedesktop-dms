# freedesktop-dms: X cursor files for the Adwaita theme.
#
# gnome-build-meta pins adwaita-icon-theme to a master commit after 51.0
# that removed the xcursor files ("cursors: Remove legacy xcursorgen based
# cursors"): mutter renders cursors itself. niri, Xwayland and Qt still need
# xcursors (niri logs "error loading xcursor ...: no default icon"), so take
# them from 51.0 and install only Adwaita/cursors next to sdk/adwaita-icon-theme.
# /usr/share/icons/default (Inherits=Adwaita) already points at them.
kind: manual

sources:
- kind: git_repo
  url: gnome:adwaita-icon-theme.git
  track: '51.0'
  ref: 51.0-0-g70ecd52fbe844304ed4f845a04a1757fa6284884

build-depends:
- gnome-build-meta.bst:buildsystems/meson.bst
- gnome-build-meta.bst:sdk/gtk.bst

runtime-depends:
- gnome-build-meta.bst:sdk/adwaita-icon-theme.bst

variables:
  strip-binaries: ''

config:
  build-commands:
  - meson setup _build --prefix=%{prefix}
  - meson install -C _build --destdir="$(pwd)/_root"
  install-commands:
  - |
    test -e _root%{datadir}/icons/Adwaita/cursors/left_ptr
    install -dm0755 "%{install-root}%{datadir}/icons/Adwaita"
    cp -a _root%{datadir}/icons/Adwaita/cursors "%{install-root}%{datadir}/icons/Adwaita/"
