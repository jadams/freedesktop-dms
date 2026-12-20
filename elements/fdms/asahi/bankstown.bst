# LV2 bass enhancement DSP plugin used by asahi-audio speaker graphs.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-rust.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

config:
  build-commands:
  - cargo build --release --locked --offline

  install-commands:
  - make install DESTDIR="%{install-root}" LIBDIR="%{libdir}"

sources:
- kind: git_repo
  url: github:chadmed/bankstown.git
  track: "*.*.*"
  ref: 1.1.0-0-ge9829c9bccf5ed73768135c0ddd506f5a6690f9e
- kind: cargo2
  ref:
  - kind: registry
    name: biquad
    version: 0.4.2
    sha: 820524f5e3e3add696ddf69f79575772e152c0e78e9f0370b56990a7e808ec3e
  - kind: registry
    name: libm
    version: 0.1.4
    sha: 7fc7aa29613bd6a620df431842069224d8bc9011086b1db4c0e0cd47fa03ec9a
  - kind: registry
    name: lv2
    version: 0.6.0
    sha: 81300c8058a7747013c8f3e27e76eeceb8226621283d30d787b970019d8404f6
  - kind: registry
    name: lv2-atom
    version: 2.0.0
    sha: 951b4e7b10349d32b7b7a26c15bd0f9cf42790b59531093d474f6964f5cba971
  - kind: registry
    name: lv2-core
    version: 3.0.0
    sha: d50100435f793b25e9fcfe89c227dc1b1ca93bbfae0f3710149263fe4ba049de
  - kind: registry
    name: lv2-core-derive
    version: 2.1.1
    sha: 7bf98f786ecb49030330834aaa458f84bbaf545d7084cf3dcb2fab2f03a1838b
  - kind: registry
    name: lv2-midi
    version: 1.2.0
    sha: ad23e6bcd0036b1859992b92bbf1855f99ed648886ed9ad9a32fc4ecf2a20f74
  - kind: registry
    name: lv2-sys
    version: 2.0.0
    sha: 9dd0f9e7de3649dcec348de51cbf611ab88688b97c0ce038f8c07b996b2a8e30
  - kind: registry
    name: lv2-units
    version: 0.1.3
    sha: 02b9470e6f71a96c49ce27ff15838b27f4f07300dec810313423b70ec7adaa39
  - kind: registry
    name: lv2-urid
    version: 2.1.0
    sha: 8c0803444d1e66fbdbc345ef8243470979f8bab570cdaf0cada4586fc1624e68
  - kind: registry
    name: proc-macro2
    version: 1.0.69
    sha: 134c189feb4956b20f6f547d2cf727d4c0fe06722b20a0eec87ed445a97f92da
  - kind: registry
    name: quote
    version: 1.0.33
    sha: 5267fca4496028628a95160fc423a33e8b2e6af8a5302579e322e4b520293cae
  - kind: registry
    name: syn
    version: 1.0.109
    sha: 72b64191b275b66ffe2469e8af2c1cfe3bafa67b529ead792a6d0160888b4237
  - kind: registry
    name: unicode-ident
    version: 1.0.12
    sha: 3354b9ac3fae1ff6755cb6db53683adb661634f67557942dea4facebec0fee4b
  - kind: registry
    name: urid
    version: 0.1.0
    sha: 6828b5d766e783093935fb2f23f26ffb28b7cb9313921cec67db8ca09f38a6a4
  - kind: registry
    name: urid-derive
    version: 0.1.1
    sha: 819eee2ef008e55b0a415ed356db7772d0ad94ae499f0043015111fc34703644
  - kind: registry
    name: wmidi
    version: 3.1.0
    sha: ca299959bb6d529c2bee3feb517899959da3052c4a29eea0a8ff568b825eb6cf
