# freedesktop-dms: delta downloads for /usr updates. fdms-update (what DMS's
# updater runs) starts fdms-delta-prefetch, which rebuilds the next /usr image
# from the installed ones plus the chunks they lack and points
# systemd-sysupdate at it, then runs updatectl update; see the scripts.
kind: manual

sources:
- kind: local
  path: files/fdms/delta

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- fdms/deps/desync.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    install -Dm0755 fdms-delta-prefetch -t "%{install-root}%{libexecdir}"
    install -Dm0755 fdms-update -t "%{install-root}%{bindir}"
    install -Dm0644 fdms-delta-prefetch.service -t "%{install-root}%{indep-libdir}/systemd/system"
    install -Dm0644 50-fdms-delta-prefetch.rules -t "%{install-root}%{datadir}/polkit-1/rules.d"
