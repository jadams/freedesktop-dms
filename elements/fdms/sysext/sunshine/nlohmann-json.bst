# Header-only JSON library, needed to build Sunshine
kind: cmake

sources:
- kind: git_repo
  url: github:nlohmann/json.git
  track: v*
  ref: v3.12.0-0-g55f93686c01528224f448c19128836e7df245f72

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/cmake.bst

variables:
  cmake-local: >-
    -DJSON_BuildTests=OFF
    -DJSON_Install=ON
