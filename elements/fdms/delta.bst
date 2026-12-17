# freedesktop-dms: delta downloads for /usr updates. fdms-update (what DMS's
# updater runs) rebuilds the next /usr image from the installed ones plus the
# chunks they lack (fdms-delta), points systemd-sysupdate at it and installs
# the update through systemd-sysupdated's D-Bus API; see the scripts.
kind: manual

sources:
- kind: local
  path: files/fdms/delta

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- fdms/deps/desync.bst
- gnome-build-meta.bst:sdk/pygobject.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    install -Dm0755 fdms-delta -t "%{install-root}%{libexecdir}"
    install -Dm0755 fdms-update -t "%{install-root}%{bindir}"
    install -Dm0644 org.freedesktop-dms.update.policy -t "%{install-root}%{datadir}/polkit-1/actions"
