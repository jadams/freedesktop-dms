# Apple Silicon DSP graphs, FIR impulse responses, and WirePlumber/PipeWire
# configuration drop-ins.
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst

depends:
- fdms/asahi/bankstown.bst
- fdms/asahi/triforce.bst
- fdms/asahi/lsp-plugins.bst
- fdms/asahi/speakersafetyd.bst

config:
  build-commands:
  - make

  install-commands:
  - make install DESTDIR="%{install-root}" PREFIX="%{prefix}"

sources:
- kind: git_repo
  url: github:AsahiLinux/asahi-audio.git
  track: v*
  ref: v5.0-0-g13ca3dd2bee5e6c03a5c7a0270e691e1412d09bd
