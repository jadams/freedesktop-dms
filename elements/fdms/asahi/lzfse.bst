# Apple LZFSE compression library (required by asahi_firmware / asahi-fwextract).
kind: manual

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-cmake.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

config:
  configure-commands:
  - >-
    cmake -B _build -G Ninja
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
    -DCMAKE_INSTALL_PREFIX="%{prefix}"
    -DCMAKE_INSTALL_LIBDIR="%{libdir}"
    -DBUILD_SHARED_LIBS=ON
    -DLZFSE_DISABLE_TESTS=ON

  build-commands:
  - cmake --build _build -j${JOBS}

  install-commands:
  - env DESTDIR="%{install-root}" cmake --install _build

sources:
- kind: git_repo
  url: github:lzfse/lzfse.git
  track: lzfse-*
  ref: lzfse-1.0-0-g88e2d2788b4021d0b2eb9fe2d97352ae9190f128
