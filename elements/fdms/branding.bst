# freedesktop-dms: the OS logo and the boot splash. Replaces
# gnomeos-deps/plymouth-gnome-theme.bst (see gnome-build-meta.bst), so the
# initramfs gets our boot logo too.
#
# freedesktop-dms.svg: os-release's LOGO (patch 0001) names this icon, and DMS
# shows it wherever it uses the OS logo (the bar's launcher button, the
# greeter). It is white because DMS tints the logo with the theme's text
# color (zdots patch 0003), and tinting only scales a light image.
#
# boot-logo.png: the logo and name under the firmware logo of Plymouth's bgrt
# theme (white on transparent, 40 px high like GNOME's).
kind: manual

sources:
- kind: local
  path: files/fdms/branding

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- gnome-build-meta.bst:core-deps/plymouth.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - install -Dm0644 freedesktop-dms.svg -t "%{install-root}%{datadir}/icons/hicolor/scalable/apps"
  - install -Dm0644 plymouthd.defaults "%{install-root}%{datadir}/plymouth/plymouthd.defaults"
  - install -Dm0644 boot-logo.png "%{install-root}%{datadir}/plymouth/themes/spinner/watermark.png"

public:
  bst:
    overlap-whitelist:
    - '%{datadir}/plymouth/plymouthd.defaults'
