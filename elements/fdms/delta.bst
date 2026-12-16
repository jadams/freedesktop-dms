# freedesktop-dms: delta downloads for /usr updates. fdms-delta-prefetch
# rebuilds the next /usr image from the installed ones plus the chunks they
# lack, then points systemd-sysupdate at it; see the script for the details.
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
    install -Dm0644 fdms-delta-prefetch.service fdms-delta-prefetch.timer -t "%{install-root}%{indep-libdir}/systemd/system"
    install -d "%{install-root}%{indep-libdir}/systemd/system/timers.target.wants"
    ln -s ../fdms-delta-prefetch.timer "%{install-root}%{indep-libdir}/systemd/system/timers.target.wants/"
