# Headless LV2 DSP plugins from lsp-plugins (required by aurora-audio graphs:
# loud_comp_mono, mb_compressor_stereo, compressor_stereo).
# Built with FEATURES='lv2' (no UI/X11/OpenGL/Cairo/JACK dependencies).
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:components/pkg-config.bst
- fdms/asahi/lv2.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/cairo.bst
- freedesktop-sdk.bst:components/fontconfig.bst
- freedesktop-sdk.bst:components/freetype.bst
- freedesktop-sdk.bst:components/sndfile.bst

config:
  configure-commands:
  - make config FEATURES='lv2' PREFIX='%{prefix}' LIBDIR='%{libdir}'

  build-commands:
  - make -j${JOBS}

  install-commands:
  - make install DESTDIR='%{install-root}'

sources:
- kind: tar
  url: github_files:lsp-plugins/lsp-plugins/releases/download/1.2.37/lsp-plugins-src-1.2.37.tar.gz
  ref: ae7f22b249b41a37db965229ae2ab7237330f83279369f9961277d8bf10d2df4
