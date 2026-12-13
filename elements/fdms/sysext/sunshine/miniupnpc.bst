# UPnP client library, used by Sunshine to open its ports on the router
kind: cmake

sources:
- kind: git_repo
  url: github:miniupnp/miniupnp.git
  track: miniupnpc_*
  ref: miniupnpc_2_3_5-0-ge1db7c47295d38b2b416c892779dae9afa434016

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/cmake.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

variables:
  command-subdir: miniupnpc
  cmake-local: >-
    -DUPNPC_BUILD_SHARED=ON
    -DUPNPC_BUILD_STATIC=OFF
    -DUPNPC_BUILD_TESTS=OFF
    -DUPNPC_BUILD_SAMPLE=OFF
