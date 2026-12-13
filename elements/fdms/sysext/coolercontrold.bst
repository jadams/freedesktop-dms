# CoolerControl daemon with its built-in web UI (http://localhost:11987).
# The release tarball already contains the built UI
# (coolercontrold/resources/app), so no Node.js is needed. The Rust crates
# come from upstream's vendor tarball, which also carries the .cargo config
# that points cargo at them.
kind: manual

sources:
- kind: tar
  url: gitlab:api/v4/projects/30707566/packages/generic/coolercontrol/5.2.0/coolercontrol-5.2.0.tar.gz
  ref: 27a0d7653bc22acde8d97a5d09b448c882840b1409bf4737598c8850bbcd45b9
  # the tarball's first entry is ./, which the default base-dir would pick
  base-dir: coolercontrol-5.2.0
- kind: tar
  url: gitlab:api/v4/projects/30707566/packages/generic/coolercontrol/5.2.0/coolercontrold-vendor-5.2.0.tar.gz
  ref: 4dc72d5c24216bd06afc295a90c059ab9cf93c543032d8e5708835e0e203739f
  base-dir: ''
  directory: coolercontrold

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-rust.bst
- freedesktop-sdk.bst:components/pkg-config.bst

runtime-depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
# dlopen()ed for AMD GPU support
- freedesktop-sdk.bst:components/libdrm.bst

environment:
  MAXJOBS: '%{max-jobs}'

environment-nocache:
- MAXJOBS

variables:
  command-subdir: coolercontrold

config:
  build-commands:
  - cargo build --release --locked --offline --jobs "${MAXJOBS}" -p coolercontrold

  install-commands:
  - install -Dm0755 target/release/coolercontrold -t "%{install-root}%{bindir}"
  - install -Dm0644 systemd/coolercontrold.service -t "%{install-root}%{indep-libdir}/systemd/system"
  - install -Dm0644 man/coolercontrold.8 -t "%{install-root}%{mandir}/man8"
  - install -Dm0644 LICENSE "%{install-root}%{datadir}/licenses/coolercontrold/LICENSE"
  - |
    # Started at boot whenever the extension is merged
    mkdir -p "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants"
    ln -s ../coolercontrold.service "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants/"
