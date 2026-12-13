# Sunshine's FFmpeg: LizardByte's build-deps superbuild at the commit
# Sunshine pins (third-party/build-deps), built from source instead of
# downloading its prebuilt release. It produces static libavcodec, libavutil
# and libswscale with Sunshine's patches, libcbs (FFmpeg's coded bitstream
# code as a library), and static x264, x265 and SVT-AV1 for software
# encoding. Build-only: everything is linked into the sunshine binary.
#
# Sources mirror build-deps' submodules (git ls-tree HEAD third-party/FFmpeg)
# and the CPM packages in its package-lock.cmake; update them together.
kind: cmake

sources:
- kind: git_repo
  url: github:LizardByte/build-deps.git
  track: v*
  ref: v2026.910.121303-0-ga1fe2841cbc0d8c4501a1006d2d1cb88f219cc8c
- kind: git_module
  url: github:FFmpeg/FFmpeg.git
  path: third-party/FFmpeg/FFmpeg
  ref: bf1b838f2ab88b4f8fd83443325c782ea0e0f7fa
- kind: git_module
  url: github:LizardByte-infrastructure/x264.git
  path: third-party/FFmpeg/x264
  ref: b35605ace3ddf7c1a5d67a2eb553f034aef41d55
- kind: git_module
  url: github:LizardByte-infrastructure/x265_git.git
  path: third-party/FFmpeg/x265_git
  ref: 1d117bed4747758b51bd2c124d738527e30392cb
- kind: git_module
  url: github:LizardByte-infrastructure/SVT-AV1.git
  path: third-party/FFmpeg/SVT-AV1
  ref: 9292ec8e32bce26f781f277ec8739b53426c4300
- kind: git_module
  url: github:KhronosGroup/Vulkan-Headers.git
  path: third-party/FFmpeg/Vulkan-Headers
  ref: ee2ec5fd83dafce291024683b50dc89219333076
- kind: git_module
  url: github:KhronosGroup/Vulkan-Loader.git
  path: third-party/FFmpeg/Vulkan-Loader
  ref: b8b96a2862bff1eed468e602d43f706beae89cf1
# The AMF submodule (v1.5.2) is 1.3 GB of mostly binaries; build-deps only
# copies its public headers, which AMD also publishes on their own.
- kind: tar
  url: github_files:GPUOpen-LibrariesAndSDKs/AMF/releases/download/v1.5.2/AMF-headers-v1.5.2.tar.gz
  ref: d3c12eb324edf05e214608b6a395a51dd95770ed9d45520185d6c3a206811c99
  base-dir: amf-headers-v1.5.2/AMF
  directory: third-party/FFmpeg/AMF/amf/public/include
# CPM packages, handed to CPM as local sources below
- kind: git_repo
  url: github:FFmpeg/nv-codec-headers.git
  track: n11.0.*
  ref: n11.0.10.3-0-g625b3199e94db49e3bb0dc797fc4cffbf7115d81
  directory: cpm/nv-codec-headers-11
- kind: git_repo
  url: github:FFmpeg/nv-codec-headers.git
  track: n12.0.*
  ref: n12.0.16.2-0-g956b49b0d3a19465e8eb997b7e39c548ad9dd4b2
  directory: cpm/nv-codec-headers-12
- kind: git_repo
  url: github:FFmpeg/nv-codec-headers.git
  track: n13.0.*
  ref: n13.0.19.1-0-g88fee5c37318c991a8762d423530f91681e32e3a
  directory: cpm/nv-codec-headers-13
- kind: git_repo
  url: github:FFmpeg/nv-codec-headers.git
  track: n13.1.*
  ref: n13.1.15.0-0-g0a6fba9a2820628b8103464f4c8753ee05838baa
  directory: cpm/nv-codec-headers-13.1
- kind: git_repo
  url: github:intel/libva.git
  track: '2.*'
  ref: 2.24.1-0-g710eb465c6277ee2cac3e6948767b01eebe7e77a
  directory: cpm/libva
- kind: patch_queue
  path: patches/sunshine-build-deps

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/cmake.bst
- freedesktop-sdk.bst:sdk.bst
- freedesktop-sdk.bst:components/nasm.bst
- freedesktop-sdk.bst:components/git.bst
# clang, for FFmpeg's cuda_llvm (CUDA filters), which upstream enables
- freedesktop-sdk.bst:components/llvm.bst

variables:
  # build-deps passes make's --jobs=N to the nested builds that inherit the
  # generator (Vulkan-Loader), which ninja rejects; upstream uses make too
  generator: Unix Makefiles
  ffmpeg-prefix: '%{prefix}/lib/sunshine-ffmpeg'
  # build-deps installs x264, x265 and SVT-AV1 into FFMPEG_INSTALL_PREFIX
  # during the build and builds FFmpeg against them, so the prefix must be
  # writable: it lives in the build directory and is copied at install time.
  # Sunshine expects the libraries in lib/, not the multiarch libdir.
  stage-prefix: '%{build-root}/_prefix'
  cmake-local: >-
    -DBUILD_ALL=OFF
    -DBUILD_ALL_SUNSHINE=ON
    -DFFMPEG_INSTALL_PREFIX=%{stage-prefix}
    -DCMAKE_INSTALL_LIBDIR=lib
    -DCPM_nv_codec_headers_11_SOURCE=%{build-root}/cpm/nv-codec-headers-11
    -DCPM_nv_codec_headers_12_SOURCE=%{build-root}/cpm/nv-codec-headers-12
    -DCPM_nv_codec_headers_13_SOURCE=%{build-root}/cpm/nv-codec-headers-13
    -DCPM_nv_codec_headers_13_1_SOURCE=%{build-root}/cpm/nv-codec-headers-13.1
    -DCPM_libva_SOURCE=%{build-root}/cpm/libva
  strip-binaries: ''

config:
  install-commands:
  - cmake --install %{build-dir}
  - |
    mkdir -p "%{install-root}%{ffmpeg-prefix}"
    cp -a "%{stage-prefix}"/. "%{install-root}%{ffmpeg-prefix}/"
