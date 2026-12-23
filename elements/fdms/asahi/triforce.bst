# LV2 MVDR beamformer plugin used by aurora-audio microphone graphs.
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
  url: github:chadmed/triforce.git
  track: "*.*.*"
  ref: 0.4.0-0-gfcb42cafe9c9cef9d517d95d1efb30abcdb3a266
- kind: cargo2
  ref:
  - kind: registry
    name: approx
    version: 0.5.1
    sha: cab112f0a86d568ea0e627cc1d6be74a1e9cd55214684db5561995f6dad897c6
  - kind: registry
    name: autocfg
    version: 1.5.1
    sha: f2032f911046de80f0a198e0901378627c33f59ea0ac00e363d481118bd70a53
  - kind: registry
    name: bytemuck
    version: 1.25.2
    sha: 95832e849adfb21180ccb6826a99da14e5d266ae5c2e668e1602cf234f153797
  - kind: registry
    name: glam
    version: 0.30.10
    sha: 19fc433e8437a212d1b6f1e68c7824af3aed907da60afa994e7f542d18d12aa9
  - kind: registry
    name: glam
    version: 0.31.1
    sha: 556f6b2ea90b8d15a74e0e7bb41671c9bdf38cd9f78c284d750b9ce58a2b5be7
  - kind: registry
    name: glam
    version: 0.32.1
    sha: f70749695b063ecbf6b62949ccccde2e733ec3ecbbd71d467dca4e5c6c97cca0
  - kind: registry
    name: glam
    version: 0.33.12
    sha: 37bfe73dc8ec21f54d181e5a60554327ec3f1c600c455a75ccbfc65d2106a6c4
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
    name: matrixmultiply
    version: 0.3.11
    sha: 3f607c237553f086e7043417a51df26b2eb899d3caff94e6a67592ff992fedc7
  - kind: registry
    name: nalgebra
    version: 0.35.0
    sha: adc43a60c217b0c6ff46e47f26911015ad8d2e5a8be1af668c67e370d99a4346
  - kind: registry
    name: nalgebra-macros
    version: 0.3.0
    sha: 973e7178a678cfd059ccec50887658d482ce16b0aa9da3888ddeab5cd5eb4889
  - kind: registry
    name: num-bigint
    version: 0.4.8
    sha: c89e69e7e0f03bea5ef08013795c25018e101932225a656383bd384495ecc367
  - kind: registry
    name: num-complex
    version: 0.4.6
    sha: 73f88a1307638156682bada9d7604135552957b7818057dcef22705b4d509495
  - kind: registry
    name: num-integer
    version: 0.1.47
    sha: 7ce2d95d4b3734dc35aa2f45e1aa22cd416814592a4f9d9205e11affd5b8e10b
  - kind: registry
    name: num-rational
    version: 0.4.2
    sha: f83d14da390562dca69fc84082e73e548e1ad308d24accdedd2720017cb37824
  - kind: registry
    name: num-traits
    version: 0.2.19
    sha: 071dfc062690e90b734c0b2273ce72ad0ffa95f0c74596bc250dcfd960262841
  - kind: registry
    name: proc-macro2
    version: 1.0.107
    sha: 985e7ec9bb745e6ce6535b544d84d6cd6f7ad8bd711c398938ae983b91a766d9
  - kind: registry
    name: quote
    version: 1.0.47
    sha: 1fbf4db142a473a8d80c26bbf18454ed458bf8d26c8219c331daecfdbd079001
  - kind: registry
    name: rawpointer
    version: 0.2.1
    sha: 60a357793950651c4ed0f3f52338f53b2f809f32d83a07f72909fa13e4c6c1e3
  - kind: registry
    name: safe_arch
    version: 1.2.0
    sha: 42c6efa15875e6ecb39ca61fb0b0c1a40b84fac5a5ffe71eef7d1000c8eb3f5f
  - kind: registry
    name: simba
    version: 0.10.2
    sha: f1a7200d82ff1c7b4235efd12f11e2537a402c91cf83a5cb97ce80eef787fde7
  - kind: registry
    name: syn
    version: 1.0.109
    sha: 72b64191b275b66ffe2469e8af2c1cfe3bafa67b529ead792a6d0160888b4237
  - kind: registry
    name: syn
    version: 2.0.119
    sha: 872831b642d1a07999a962a351ed35b955ea2cfc8f3862091e2a240a84f17297
  - kind: registry
    name: typenum
    version: 1.20.1
    sha: b6f5e870be6c3b371b77fe0ee0bafb859fa4964b4404c27de1d380043c4dda20
  - kind: registry
    name: unicode-ident
    version: 1.0.26
    sha: d245f478577f809a851594d02313b640fb437e0bb33866753cff937863096954
  - kind: registry
    name: urid
    version: 0.1.0
    sha: 6828b5d766e783093935fb2f23f26ffb28b7cb9313921cec67db8ca09f38a6a4
  - kind: registry
    name: urid-derive
    version: 0.1.1
    sha: 819eee2ef008e55b0a415ed356db7772d0ad94ae499f0043015111fc34703644
  - kind: registry
    name: wide
    version: 1.7.1
    sha: d920ac99c3c8edce110cb8d07dbb324d6d026011dce85b1e9355b70f0adacc4f
  - kind: registry
    name: wmidi
    version: 3.1.0
    sha: ca299959bb6d529c2bee3feb517899959da3052c4a29eea0a8ff568b825eb6cf
