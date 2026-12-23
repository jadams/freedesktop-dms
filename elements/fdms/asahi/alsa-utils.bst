# aplay, arecord and amixer, which speakerguardd runs to check the speaker card.
kind: autotools

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/alsa-lib.bst

variables:
  autogen: autoreconf -ivf
  conf-local: >-
    --disable-alsaconf
    --disable-alsaloop
    --disable-alsamixer
    --disable-bat
    --disable-nhlt
    --disable-nls
    --disable-rst2man
    --disable-xmlto

config:
  build-commands:
  - |
    make -C include
    make -C amixer
    make -C aplay

  install-commands:
  - |
    make -C amixer install DESTDIR="%{install-root}"
    make -C aplay install DESTDIR="%{install-root}"

sources:
- kind: git_repo
  url: github:alsa-project/alsa-utils.git
  track: v*
  ref: v1.2.16-0-g9feb22ba45b48729729c8d194aaf1bc082a6842a
