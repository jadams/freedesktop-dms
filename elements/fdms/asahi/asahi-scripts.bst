# Asahi Linux system scripts, hardware udev/systemd presets, and non-downgrading
# boot.bin refresh service for Apple Silicon (aarch64).
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst

runtime-depends:
- fdms/asahi/aura.bst
- fdms/asahi/u-boot.bst
- fdms/asahi/asahi-firmware.bst

variables:
  strip-binaries: ''

config:
  build-commands:
  - make PREFIX="%{prefix}" CONFIG_DIR="%{sysconfdir}/default"

  install-commands:
  - |
    make install install-macsmc-battery install-udev-hwdb \
      DESTDIR="%{install-root}" \
      PREFIX="%{prefix}" \
      SYS_PREFIX="%{prefix}" \
      CONFIG_DIR="%{sysconfdir}/default"
    install -Dm0644 fdms-asahi/update-m1n1.default "%{install-root}%{sysconfdir}/default/update-m1n1"
    install -Dm0755 fdms-asahi/asahi-update-m1n1 "%{install-root}%{libexecdir}/asahi-update-m1n1"
    install -Dm0644 fdms-asahi/asahi-update-m1n1.service "%{install-root}%{indep-libdir}/systemd/system/asahi-update-m1n1.service"
    install -d "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants"
    ln -s ../asahi-update-m1n1.service "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants/asahi-update-m1n1.service"

sources:
- kind: git_repo
  url: github:AsahiLinux/asahi-scripts.git
  track: '20*'
  ref: 20261205-0-g11a9b757c164051f7fa2e0895b660b74541c3c43
- kind: local
  path: files/fdms/asahi
  directory: fdms-asahi
