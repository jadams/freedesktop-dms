# Asahi Linux m1n1 stage-2 bootloader payload for Apple Silicon (aarch64).
# Installed to /usr/lib/asahi-boot/m1n1.bin for update-m1n1 concatenation with
# kernel DTBs and u-boot-nodtb.bin.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-rust.bst
- freedesktop-sdk.bst:components/rust-src.bst

environment:
  CARGO_NET_OFFLINE: "true"

variables:
  strip-binaries: ''

config:
  build-commands:
  - |
    # Merge rust-src's vendored crates so -Z build-std=alloc,core runs offline
    cp -rn /usr/lib/rustlib/src/rust/vendor/* .vendored-crates/
    make -j${JOBS} \
      RELEASE=1 \
      BUILDSTD=1 \
      M1N1_VERSION_TAG=v2.0.1 \
      CARGO_RUSTFLAGS="" \
      CARGO_FLAGS="-Z build-std=alloc,core --offline --locked" \
      build/m1n1.bin

  install-commands:
  - |
    install -Dm0644 build/m1n1.bin "%{install-root}%{indep-libdir}/asahi-boot/m1n1.bin"
    printf 'v2.0.1\n' > "%{install-root}%{indep-libdir}/asahi-boot/m1n1.version"

sources:
- kind: git_repo
  url: github:AsahiLinux/m1n1.git
  track: v*
  ref: v2.0.1-0-g5e3a756398bfe50189a1018ff2b876d61d395c08
- kind: cargo2
  cargo-lock: rust/Cargo.lock
  ref:
  - kind: registry
    name: bitflags
    version: 2.13.0
    sha: b4388bee8683e3d04af747c73422af53102d2bd24d9eadb6cbc100baef4b43f8
  - kind: git
    name: fatfs
    version: 0.4.0
    repo: github:rafalh/rust-fatfs
    commit: 4eccb50d011146fbed20e133d33b22f3c27292e7
    query:
      rev: 4eccb50d011146fbed20e133d33b22f3c27292e7
  - kind: registry
    name: log
    version: 0.4.33
    sha: 0ceec5bc11778974d1bcb055b18002eba7f4b3518b6a0081b3af5f21666da9ad
  - kind: registry
    name: sha1_smol
    version: 1.0.1
    sha: bbfa15b3dddfee50a0fff136974b3e1bde555604ba463834a7eb7deb6417705d
  - kind: registry
    name: uuid
    version: 1.23.4
    sha: bf80a72845275afea99e7f2b434723d3bc7e38470fcd1c7ed39a599c73319a53
