# freedesktop-dms: the OS logo (named by os-release's LOGO, shown by DMS) and
# the boot splash logo. Replaces gnomeos-deps/plymouth-gnome-theme.bst (see
# gnome-build-meta.bst), so the initramfs gets the boot logo too.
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
