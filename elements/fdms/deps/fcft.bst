kind: meson

sources:
- kind: git_repo
  url: codeberg:dnkl/fcft.git
  track: "*"
  ref: 3.3.3-0-g38de2ae450df667ac71ba4811fe535aa1954a217

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/meson.bst
- freedesktop-sdk.bst:components/pkg-config.bst
- freedesktop-sdk.bst:components/scdoc.bst
- fdms/deps/tllist.bst

depends:
- freedesktop-sdk.bst:components/fontconfig.bst
- freedesktop-sdk.bst:components/pixman.bst
- freedesktop-sdk.bst:components/freetype.bst
- freedesktop-sdk.bst:components/harfbuzz.bst
- fdms/deps/utf8proc.bst

variables:
  meson-local: >-
    -Dgrapheme-shaping=enabled
    -Drun-shaping=enabled
