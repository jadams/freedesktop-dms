# Speaker protection (speakerguardd v2) with this Mac's own Apple tuning, and
# aurora-speaker-upgrade, which at boot fetches a missing tuning (about 26 MB)
# from Apple's restore image. Without protection the kernel keeps the speakers
# at a safe, quiet level.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:public-stacks/buildsystem-rust.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/pipewire.bst
- freedesktop-sdk.bst:components/python3.bst
- freedesktop-sdk.bst:components/python3-cryptography.bst
- freedesktop-sdk.bst:components/systemd.bst
- freedesktop-sdk.bst:components/util-linux.bst
- fdms/asahi/alsa-utils.bst
- fdms/asahi/lzfse.bst

variables:
  # aurora-speaker-upgrade only recognises v2 under the names distributions give it
  v2-libexecdir: '%{libexecdir}/speakerguardd-v2'
  # not %{libdir}: the self-check only trusts plugins in /usr/lib/lv2 or /usr/lib64/lv2
  lv2-bundle: '%{indep-libdir}/lv2/sgv2.lv2'

config:
  build-commands:
  - cargo build --release --locked --offline -p sgv2-core -p sgv2-lv2 -p sgv2-supervisor -p aurora-speaker-tuning

  install-commands:
  - |
    install -Dm0755 -t "%{install-root}%{bindir}" target/release/aurora-speaker-tuning
    install -Dm0755 -t "%{install-root}%{v2-libexecdir}" target/release/speakerguardd \
      packaging/session/speakerguardd-{provision,gate,selfcheck,session}
    install -Dm0644 -t "%{install-root}%{v2-libexecdir}" packaging/session/{wiring,gen}.py
    install -Dm0755 -t "%{install-root}%{lv2-bundle}" target/release/libsgv2_lv2.so
    install -Dm0644 -t "%{install-root}%{lv2-bundle}" crates/sgv2-lv2/lv2/sgv2.lv2/*.ttl
    install -Dm0644 -t "%{install-root}%{datadir}/speakerguardd" packaging/session/{gate,parity}.json
    install -Dm0644 -t "%{install-root}%{datadir}/speakerguardd/pipewire" packaging/pipewire/sgv2-*.conf
    install -Dm0644 -t "%{install-root}%{datadir}/speakerguardd/wireplumber" packaging/wireplumber/60-sgv2-*.conf
    make -C packaging/upgrade install DESTDIR="%{install-root}" PREFIX="%{prefix}"

  - |
    # Rename the units as Fedora's speakerguardd-v2 package does
    system="%{install-root}%{indep-libdir}/systemd/system"
    user="%{install-root}%{indep-libdir}/systemd/user"
    install -d "${user}"
    for unit in packaging/systemd/*; do
      name="$(basename "${unit}")"
      case "${name}" in
        speakerguardd-graph.service|speakerguardd-session.service) dir="${user}" ;;
        *) dir="${system}" ;;
      esac
      sed -e 's@/usr/libexec/speakerguardd/@%{v2-libexecdir}/@g' \
          -e 's@^ExecStart=/usr/bin/speakerguardd @ExecStart=%{v2-libexecdir}/speakerguardd @' \
          -e 's@\bspeakerguardd\(-[a-z]\+\)\?\.\(service\|path\)\b@speakerguardd-v2\1.\2@g' \
          "${unit}" > "${dir}/${name/speakerguardd/speakerguardd-v2}"
    done
    grep -q '^ExecStart=%{v2-libexecdir}/speakerguardd ' "${system}/speakerguardd-v2.service"

    # Linked here, not by presets, which an updated system does not apply again
    install -d "${system}"/{multi-user,sleep}.target.wants "${user}/pipewire.service.wants"
    ln -s ../speakerguardd-v2.service ../speakerguardd-v2-mic.service ../speakerguardd-v2-seat.path \
      ../aurora-speaker-upgrade.service "${system}/multi-user.target.wants/"
    ln -s ../speakerguardd-v2-sleep.service "${system}/sleep.target.wants/"
    ln -s ../speakerguardd-v2-graph.service ../speakerguardd-v2-session.service "${user}/pipewire.service.wants/"

sources:
- kind: git_repo
  url: github:aurora-silicon/speakerguardd.git
  track: aurora-beta*
  ref: aurora-beta3-0-g8fda6b077471fb1fe02e2220e36f876709d23da2
- kind: cargo2
  ref:
  - kind: registry
    name: adler2
    version: 2.0.1
    sha: 320119579fcad9c21884f5c4861d16174d0e06250625266f50fe6898340abefa
  - kind: registry
    name: autocfg
    version: 1.5.1
    sha: f2032f911046de80f0a198e0901378627c33f59ea0ac00e363d481118bd70a53
  - kind: registry
    name: bitflags
    version: 2.13.2
    sha: 3ded4057c258ba199e2d26386d3af3780957ecaee6c4ef4041c6b4b8b97c0b06
  - kind: registry
    name: block-buffer
    version: 0.10.4
    sha: 3078c7629b62d3f0439517fa394996acacc5cbc91c5a20d8c658e77abd503a71
  - kind: registry
    name: cfg-if
    version: 1.0.5
    sha: 4e7648175b45a9a48536d676f68d918270699102aa8dab5496df06904c914600
  - kind: registry
    name: chacha20
    version: 0.10.2
    sha: 65c35e4b699c7e15ccbe7ee35c005e4fc0a278d22238a2857e6ce2dadeda1b06
  - kind: registry
    name: core_detect
    version: 1.0.0
    sha: 7f8f80099a98041a3d1622845c271458a2d73e688351bf3cb999266764b81d48
  - kind: registry
    name: cpufeatures
    version: 0.2.17
    sha: 59ed5838eebb26a2bb2e58f6d5b5316989ae9d08bab10e0e6d103e656d1b0280
  - kind: registry
    name: cpufeatures
    version: 0.3.1
    sha: 5ca28b0ae3115b884660db4118d803791fd6756b6e88f39c0f3f7859060d7566
  - kind: registry
    name: crc32fast
    version: 1.5.4
    sha: 5f97d3416d5337d15c4b0d78c8c91df922ca143f57ec20e2d1c188333047ef04
  - kind: registry
    name: crypto-common
    version: 0.1.7
    sha: 78c8292055d1c1df0cce5d180393dc8cce0abec0a7102adb6c7b1eef6016d60a
  - kind: registry
    name: digest
    version: 0.10.7
    sha: 9ed9a281f7bc9b7576e61468ba615a66a5c8cfdff42420a70aa82701a3b1e292
  - kind: registry
    name: filetime
    version: 0.2.29
    sha: 5c287a33c7f0a620c38e641e7f60827713987b3c0f26e8ddc9462cc69cf75759
  - kind: registry
    name: flate2
    version: 1.1.10
    sha: 6e634e2e0ebac1ee034020da1ca582e17ffe4e0f5e985823721e168928136dcb
  - kind: registry
    name: generic-array
    version: 0.14.7
    sha: 85649ca51fd72272d7821adaf274ad91c288277713d9c18820d8499a7ff69e9a
  - kind: registry
    name: getrandom
    version: 0.4.3
    sha: 300e883d756b2e4ec94e02791f39b04b522276138852cfc41d9fb7e904106099
  - kind: registry
    name: itoa
    version: 1.0.18
    sha: 8f42a60cbdf9a97f5d2305f08a87dc4e09308d1276d28c869c684d7777685682
  - kind: registry
    name: libc
    version: 0.2.191
    sha: 65cd87c9a6d60536580b316ad985726104730a5151c99845f2490428ef91240a
  - kind: registry
    name: libm
    version: 0.2.16
    sha: b6d2cec3eae94f9f509c767b45932f1ada8350c4bdb85af2fcab4a3c14807981
  - kind: registry
    name: memchr
    version: 2.8.3
    sha: cf8baf1c55e62ffcace7a9f06f4bd9cd3f0c4beb022d3b367256b91b87513d98
  - kind: registry
    name: miniz_oxide
    version: 0.9.1
    sha: b63fbc4a50860e98e7b2aa7804ded1db5cbc3aff9193adaff57a6931bf7c4b4c
  - kind: registry
    name: num-traits
    version: 0.2.19
    sha: 071dfc062690e90b734c0b2273ce72ad0ffa95f0c74596bc250dcfd960262841
  - kind: registry
    name: proc-macro2
    version: 1.0.107
    sha: 985e7ec9bb745e6ce6535b544d84d6cd6f7ad8bd711c398938ae983b91a766d9
  - kind: registry
    name: proptest
    version: 1.12.0
    sha: b8530004ccb15eae51c7e40009fbe317f341f804db54dc033eec1c50be28cfa0
  - kind: registry
    name: quote
    version: 1.0.47
    sha: 1fbf4db142a473a8d80c26bbf18454ed458bf8d26c8219c331daecfdbd079001
  - kind: registry
    name: r-efi
    version: 6.0.0
    sha: f8dcc9c7d52a811697d2151c701e0d08956f92b0e24136cf4cf27b57a6a0d9bf
  - kind: registry
    name: rand
    version: 0.10.3
    sha: 65c9fb96cbc91e3478eaae79a69fcd3f1ae4ad052e471fe6732fff548984b4af
  - kind: registry
    name: rand_core
    version: 0.10.1
    sha: 63b8176103e19a2643978565ca18b50549f6101881c443590420e4dc998a3c69
  - kind: registry
    name: rand_xorshift
    version: 0.5.0
    sha: 60aa6af80be32871323012e02e6e65f8a7cc7890931ae421d217ad8fe0df2ccf
  - kind: registry
    name: regex-syntax
    version: 0.8.11
    sha: d6f6ff9a378485b298a5286656da665ba74413d36db0979633275d2e708145d4
  - kind: registry
    name: serde
    version: 1.0.229
    sha: 4148590afebada386688f18773da617792bf2ef03ffc1e4cbd2b1d45b023e0ba
  - kind: registry
    name: serde_core
    version: 1.0.229
    sha: 67dca2c9c51e58a4791a4b1ed58308b39c64224d349a935ab5039aa360942a48
  - kind: registry
    name: serde_derive
    version: 1.0.229
    sha: e7a5d71263a5a7d47b41f6b3f06ba276f10cc18b0931f1799f710578e2309348
  - kind: registry
    name: serde_json
    version: 1.0.154
    sha: e7e9cc8b1b85264074fbcc02a88680c4096b1e47df8f739dceb03bf482f04bd6
  - kind: registry
    name: sha2
    version: 0.10.9
    sha: a7507d819769d01a365ab707794a4084392c824f54a7a6a7862f8c3d0892b283
  - kind: registry
    name: simd-adler32
    version: 0.3.10
    sha: 3a219298ac11a56ea9a6d2120044824d6f01aeb034955e7af7bc16858527deea
  - kind: registry
    name: syn
    version: 3.0.9
    sha: d78c8dee4c7bf0e14673097256fed6142ce9d3b85a408189d07482442145823b
  - kind: registry
    name: tar
    version: 0.4.46
    sha: 3f6221d9a6003c78398e3b239969f352578258df48c8eb051caadae0015bc840
  - kind: registry
    name: typenum
    version: 1.20.1
    sha: b6f5e870be6c3b371b77fe0ee0bafb859fa4964b4404c27de1d380043c4dda20
  - kind: registry
    name: unarray
    version: 0.1.4
    sha: eaea85b334db583fe3274d12b4cd1880032beab409c0d774be044d4480ab9a94
  - kind: registry
    name: unicode-ident
    version: 1.0.27
    sha: a2c754d6c33795a1c324727428e5a7dedb5b06195f9890bdbcba760d3e246563
  - kind: registry
    name: version_check
    version: 0.9.5
    sha: 0b928f33d975fc6ad9f86c8f283853ad26bdd5b10b7f1542aa2fa15e2289105a
  - kind: registry
    name: zmij
    version: 1.0.23
    sha: 29666d0abbfad1e3dc4dcf6144730dd3a3ab225bbbdac83319345b1b44ccfc1b
