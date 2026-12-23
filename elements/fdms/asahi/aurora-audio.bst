# WirePlumber/PipeWire policy, headphone and microphone graphs for Apple Silicon.
# The speaker graphs come from speakerguardd, which generates them on the Mac.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst

depends:
- fdms/asahi/bankstown.bst
- fdms/asahi/triforce.bst
- fdms/asahi/lsp-plugins.bst
- fdms/asahi/alsa-ucm-conf-aurora.bst
- fdms/asahi/speakerguardd.bst

config:
  build-commands:
  - make

  install-commands:
  - |
    make install DESTDIR="%{install-root}" PREFIX="%{prefix}"
    install -Dm0644 fdms-asahi/99-aurora-speaker-irq.conf \
      "%{install-root}%{datadir}/wireplumber/wireplumber.conf.d/99-aurora-speaker-irq.conf"

sources:
- kind: git_repo
  url: github:aurora-silicon/asahi-audio.git
  track: main
  ref: aurora-nightly-20261208-46-gd7bc2c239e20653d3dbcace1bc18f805ee044104
- kind: patch
  path: patches/aurora-audio/0001-install-no-speaker-graphs.patch
- kind: local
  path: files/fdms/asahi
  directory: fdms-asahi
