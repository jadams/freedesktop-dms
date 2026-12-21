# CoolerControl daemon with its built-in web UI (http://localhost:11987).
# The release tarball already contains the built UI
# (coolercontrold/resources/app), so no Node.js is needed. The Rust crates
# come from upstream's vendor tarball, which also carries the .cargo config
# that points cargo at them.
kind: manual

sources:
- kind: tar
  url: gitlab:api/v4/projects/30707566/packages/generic/coolercontrol/5.2.1/coolercontrol-5.2.1.tar.gz
  ref: 69ccf220bc2ac0d4d9f4fdf95a5f6b46a609ea08dc30254b0f71f00db528dd91
  # the tarball's first entry is ./, which the default base-dir would pick
  base-dir: coolercontrol-5.2.1
- kind: tar
  url: gitlab:api/v4/projects/30707566/packages/generic/coolercontrol/5.2.1/coolercontrold-vendor-5.2.1.tar.gz
  ref: c7189dc55beb253b76ea59af52a8267d18410abafd5d0584fcf8d485944e08db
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
