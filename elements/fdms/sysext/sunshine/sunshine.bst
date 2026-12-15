# Sunshine, a game streaming host for Moonlight clients, built from source.
#
# - FFmpeg comes from ffmpeg.bst (LizardByte's build-deps, built here)
#   instead of the prebuilt archive Sunshine's build would download.
# - The web UI's npm packages are BuildStream sources (generated, see
#   below), loaded into npm's cache so `npm ci --offline` works.
# - CUDA (cuda.bst) is for NVIDIA KMS capture; NVENC itself only needs the
#   driver.
# - patches/sunshine/: build fixes for an offline build against our libraries.
# - No libnuma: ffmpeg.bst's x265 is built without NUMA support, so the
#   FFmpeg link libraries are given without it.
kind: cmake

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/cmake.bst
- freedesktop-sdk.bst:sdk.bst
- freedesktop-sdk.bst:components/glslang.bst
# pkg-config files for the unit and udev rule directories
- freedesktop-sdk.bst:components/systemd.bst
- freedesktop-sdk.bst:components/python3-jinja2.bst
- freedesktop-sdk.bst:components/vulkan-headers.bst
- freedesktop-sdk-extra.bst:components/nodejs.bst
- fdms/sysext/sunshine/cuda.bst
- fdms/sysext/sunshine/ffmpeg.bst
- fdms/sysext/sunshine/nlohmann-json.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk-extra.bst:components/boost.bst
- freedesktop-sdk.bst:components/curl.bst
- freedesktop-sdk.bst:components/glib.bst
- freedesktop-sdk.bst:components/libcap.bst
- freedesktop-sdk.bst:components/libdrm.bst
- freedesktop-sdk.bst:components/libevdev.bst
- freedesktop-sdk.bst:components/libpulse.bst
- freedesktop-sdk.bst:components/libva.bst
- freedesktop-sdk.bst:components/openssl.bst
- freedesktop-sdk.bst:components/opus.bst
- freedesktop-sdk.bst:components/pipewire.bst
- freedesktop-sdk.bst:components/vulkan-icd-loader.bst
- freedesktop-sdk.bst:components/wayland.bst
- freedesktop-sdk.bst:components/xorg-lib-x11.bst
- freedesktop-sdk.bst:components/xorg-lib-xfixes.bst
- freedesktop-sdk.bst:components/xorg-lib-xrandr.bst
- freedesktop-sdk.bst:components/xorg-lib-xtst.bst
- zirconium.bst:deps/qt6-qtbase.bst
- zirconium.bst:deps/qt6-qtsvg.bst
- fdms/sysext/sunshine/miniupnpc.bst

environment:
  # Read by cmake/prep/build_version.cmake instead of asking git
  BUILD_VERSION: '2026.914.233613'
  BRANCH: master
  COMMIT: 63d35f702ee9e362e43263742981836ec0710384
  npm_config_cache: '%{build-root}/.npm'
  npm_config_offline: 'true'

variables:
  cmake-local: >-
    -DBUILD_DOCS=OFF
    -DBUILD_TESTS=OFF
    -DNPM_OFFLINE=ON
    -DSUNSHINE_ASSETS_DIR=share/sunshine
    -DSUNSHINE_EXECUTABLE_PATH=%{bindir}/sunshine
    -DFFMPEG_PREPARED_BINARIES=%{prefix}/lib/sunshine-ffmpeg
    -DFFMPEG_PLATFORM_LIBRARIES='va;va-drm;va-x11;X11'
    -DBOOST_USE_STATIC=OFF
    -DCMAKE_CUDA_COMPILER=%{prefix}/lib/cuda/bin/nvcc
    -DCUDAToolkit_ROOT=%{prefix}/lib/cuda
    -DGLAD_SKIP_PIP_INSTALL=ON
    -DPython_EXECUTABLE=%{bindir}/python3
    -DSUNSHINE_SYSTEM_VULKAN_HEADERS=ON

config:
  configure-commands:
    (<):
    - |
      # Load the web UI's packages into npm's cache
      find npm-cache -name '*.tgz' -print0 | xargs -0 -n 50 npm cache add

  install-commands:
  - '%{make-install}'
  - |
    # Sunshine only installs its user unit and modules-load.d file when
    # CMake finds systemd through pkg-config, and skips them silently
    # otherwise. Install them here regardless, and give the unit the
    # sunshine.service name (upstream's Alias= only exists once enabled).
    userunitdir="%{install-root}%{indep-libdir}/systemd/user"
    unit=app-dev.lizardbyte.app.Sunshine.service
    install -Dm644 -t "${userunitdir}" "%{build-dir}/${unit}"
    install -Dm644 -t "%{install-root}%{indep-libdir}/modules-load.d" \
      src_assets/linux/misc/60-sunshine.conf
    ln -sfn "${unit}" "${userunitdir}/sunshine.service"
    grep -qx 'ExecStart=%{bindir}/sunshine' "${userunitdir}/${unit}"
  - |
    # Build-only: keep the npm packages' and object files' licenses out of
    # the license collection below; the web UI bundle is already installed
    rm -rf node_modules .npm npm-cache "%{build-dir}"
  - '%{install-extra}'

public:
  initial-script:
    script: |
      #!/bin/bash
      sysroot="${1}"
      # KMS capture needs CAP_SYS_ADMIN, and CAP_SYS_NICE raises the encoder
      # threads' priority (upstream's packages set the same)
      setcap cap_sys_admin,cap_sys_nice+p "${sysroot}%{bindir}/sunshine"

sources:
- kind: git_repo
  url: github:LizardByte/Sunshine.git
  track: v*
  ref: v2026.914.233613-0-g63d35f702ee9e362e43263742981836ec0710384
# Submodules used by the Linux build (git ls-tree HEAD third-party/); the
# Windows-only ones (nvapi, ViGEmClient) and docs are left out
- kind: git_module
  url: github:LizardByte-infrastructure/Simple-Web-Server.git
  path: third-party/Simple-Web-Server
  ref: 546895a93a29062bb178367b46c7afb72da9881e
- kind: git_module
  url: github:michaeltyson/TPCircularBuffer.git
  path: third-party/TPCircularBuffer
  ref: cc520397504bb72bc6df79ff03eb72988a6dc50d
- kind: git_module
  url: github:Dav1dde/glad.git
  path: third-party/glad
  ref: 73db193f853e2ee079bf3ca8a64aa2eaf6459043
- kind: git_module
  url: github:LizardByte/libdisplaydevice.git
  path: third-party/libdisplaydevice
  ref: 6e9722f89103320c948dc1199066c9e17a69e88a
- kind: git_module
  url: github:LizardByte/libvirtualhid.git
  path: third-party/libvirtualhid
  ref: 53e1a949fc0784af716b782ddfa6c647cafd1f05
- kind: git_module
  url: github:LizardByte/lizardbyte-common.git
  path: third-party/lizardbyte-common
  ref: f9d91e1d29b7473f58e43acde4579da4e56c4abe
- kind: git_module
  url: github:moonlight-stream/moonlight-common-c.git
  path: third-party/moonlight-common-c
  ref: 62e066388f1a1b133e0bee947b9a374311a3354b
- kind: git_module
  url: github:cgutman/enet.git
  path: third-party/moonlight-common-c/enet
  ref: aca87840b57f045a1f7f9299e4b1b9b8e2a5e2f1
- kind: git_module
  url: github:sleepybishop/nanors.git
  path: third-party/moonlight-common-c/nanors
  ref: b1e3c22ca0cdc0bb83e3cd6ed1a2fc77869ed99a
- kind: git_module
  url: github:KDE/plasma-wayland-protocols.git
  path: third-party/plasma-wayland-protocols
  ref: 382dfabda886d3f2f5c067b22e5a22376685ba78
- kind: git_module
  url: github:LizardByte/tray.git
  path: third-party/tray
  ref: c329d9fd0d39dfb47f0f2fb5467e1db2e8a1d623
- kind: git_module
  url: github:LizardByte-infrastructure/wayland-protocols.git
  path: third-party/wayland-protocols
  ref: ee78491a237eaff9389a0ccf8680521d074407d3
- kind: git_module
  url: github:LizardByte-infrastructure/wlr-protocols.git
  path: third-party/wlr-protocols
  ref: bf4fc79abc359eea5a0edec0ac6d4a2b2955f82a
# Only for its package-lock.cmake (CPM pins); its own submodules are not
# needed since FFmpeg comes from ffmpeg.bst
- kind: git_module
  url: github:LizardByte/build-deps.git
  path: third-party/build-deps
  ref: a1fe2841cbc0d8c4501a1006d2d1cb88f219cc8c
- kind: patch_queue
  path: patches/sunshine
# Web UI packages from Sunshine's package-lock.json. Regenerate with
# `utils/generate-sunshine-npm-sources.py <tag>` after changing the ref
# above; do not edit by hand.
# BEGIN generated by utils/generate-sunshine-npm-sources.py
# 168 packages from package-lock.json of Sunshine v2026.914.233613
- kind: remote
  url: npm:@actions/core/-/core-3.0.1.tgz
  ref: 1c4f1ad94c257df998dec6cf26f0a86b834c16c942dffc7508e445ba7461e084
  directory: npm-cache/@actions/core
- kind: remote
  url: npm:@actions/exec/-/exec-3.0.0.tgz
  ref: dbcadd151824dbffbd134fe59d2968aa063fa7c52dbb9515247e6eba9c09cc0e
  directory: npm-cache/@actions/exec
- kind: remote
  url: npm:@actions/github/-/github-9.1.1.tgz
  ref: 415a7a042524c6e93ddff26530d2f4e94058428d37e1d062f619d1c0afdafcbf
  directory: npm-cache/@actions/github
- kind: remote
  url: npm:@actions/http-client/-/http-client-3.0.2.tgz
  ref: aacdf3c8dbed7f41af60d1a6496bdd47e1ac9820ebc287c849c508d19862ca79
  directory: npm-cache/@actions/github+@actions/http-client
- kind: remote
  url: npm:@actions/http-client/-/http-client-4.0.1.tgz
  ref: 7f4b0466ca81b3cf0f48fc5091fd3aa138d576fc6f43cb6ddce00c37644bec34
  directory: npm-cache/@actions/http-client
- kind: remote
  url: npm:@actions/io/-/io-3.0.2.tgz
  ref: 9ad0f5e5d1c6d48e495faabd97dd7cc2eb01008303a3c551c0a20c8583bacb44
  directory: npm-cache/@actions/io
- kind: remote
  url: npm:@babel/helper-string-parser/-/helper-string-parser-7.29.7.tgz
  ref: 124565ecd300d7187973060ba6b1d1c4f296e55f0489ddfd6af794f516fed127
  directory: npm-cache/@babel/helper-string-parser
- kind: remote
  url: npm:@babel/helper-validator-identifier/-/helper-validator-identifier-7.29.7.tgz
  ref: 7a31904bc45f1bb232d5e5dd797d12296f4a27fb4bf0f6d517827700f997dc1f
  directory: npm-cache/@babel/helper-validator-identifier
- kind: remote
  url: npm:@babel/parser/-/parser-7.29.8.tgz
  ref: 20f1459b23066ba65d0dec68ee59ff5e2284c72fe22f98a7153a6cccef903c80
  directory: npm-cache/@babel/parser
- kind: remote
  url: npm:@babel/types/-/types-7.29.8.tgz
  ref: 514a4ed09355fe1417f03e89c5a5f518745e2eb75a4069d25b55a3e7298069de
  directory: npm-cache/@babel/types
- kind: remote
  url: npm:@codecov/bundler-plugin-core/-/bundler-plugin-core-2.0.1.tgz
  ref: bc31789ded0af1d1ada0dcf156c79450d5431fa1fc934401b333d4fd49d87946
  directory: npm-cache/@codecov/bundler-plugin-core
- kind: remote
  url: npm:@codecov/vite-plugin/-/vite-plugin-2.0.1.tgz
  ref: b439debdcaf96f60f22bfcdda8a2abf1653999802bbaa94f8e2a85843a851f5d
  directory: npm-cache/@codecov/vite-plugin
- kind: remote
  url: npm:@intlify/core-base/-/core-base-11.4.10.tgz
  ref: 8a8212e08317374632dd8e1b9988bb15b8ecd0ca9d3182b6dc150ac19c1b0fe5
  directory: npm-cache/@intlify/core-base
- kind: remote
  url: npm:@intlify/devtools-types/-/devtools-types-11.4.10.tgz
  ref: fbb2ff0991af845b16b27eed863ee60c39830a59c99a092b644437faa9668d48
  directory: npm-cache/@intlify/devtools-types
- kind: remote
  url: npm:@intlify/message-compiler/-/message-compiler-11.4.10.tgz
  ref: 0c93af2bf4d704384628fbae7f664ff9cb82086cb5d81752f5bcfeaedd95d5bb
  directory: npm-cache/@intlify/message-compiler
- kind: remote
  url: npm:@intlify/shared/-/shared-11.4.10.tgz
  ref: 5f9ac4989e61de77cf976a1a19a9d6ec7a20b13259ed3a9a86abb17ed5b280dc
  directory: npm-cache/@intlify/shared
- kind: remote
  url: npm:@jridgewell/sourcemap-codec/-/sourcemap-codec-1.6.0.tgz
  ref: f30a35f6af8c347d01b8ff2f8662272f7d986cf21b916704d86c249a90b97e25
  directory: npm-cache/@jridgewell/sourcemap-codec
- kind: remote
  url: npm:@lucide/vue/-/vue-1.46.0.tgz
  ref: 02174f2afb94dee2b0144f42121ff2b1e486933a5724d68e82e384ddb307e053
  directory: npm-cache/@lucide/vue
- kind: remote
  url: npm:@octokit/auth-token/-/auth-token-6.0.0.tgz
  ref: ec8290d3e7194d9f04605da928ba2c868a1c5499fefe7fbef0748fa1ad1fc8da
  directory: npm-cache/@octokit/auth-token
- kind: remote
  url: npm:@octokit/core/-/core-7.0.8.tgz
  ref: c68222cfcc349ab51536237193b02665f503ec5b6aabad0cbdfc07d672764988
  directory: npm-cache/@octokit/core
- kind: remote
  url: npm:@octokit/endpoint/-/endpoint-11.0.5.tgz
  ref: 346efdbc834222173f458e05e42b8137d2f275d772fba5018902964e2db15484
  directory: npm-cache/@octokit/endpoint
- kind: remote
  url: npm:@octokit/graphql/-/graphql-9.0.5.tgz
  ref: b55872405e74e7821371f779639f2d69e434e3a480b32cdd4edfa9a776741a8e
  directory: npm-cache/@octokit/graphql
- kind: remote
  url: npm:@octokit/openapi-types/-/openapi-types-29.0.1.tgz
  ref: 5cc331df4b7f75fb0a961236319498bfc3f2bc99fb2397c58d74eb87ce607ea2
  directory: npm-cache/@octokit/openapi-types
- kind: remote
  url: npm:@octokit/plugin-paginate-rest/-/plugin-paginate-rest-14.0.0.tgz
  ref: 85aca2ee78926e2355b0db20354dbf96efa268c0ce52570bd4fa643c4cd4fff6
  directory: npm-cache/@octokit/plugin-paginate-rest
- kind: remote
  url: npm:@octokit/openapi-types/-/openapi-types-27.0.0.tgz
  ref: bdc132c5d4802ab1434f30ec051984358c779a64db7e357527db2c6eaca1ca35
  directory: npm-cache/@octokit/plugin-paginate-rest+@octokit/openapi-types
- kind: remote
  url: npm:@octokit/types/-/types-16.0.0.tgz
  ref: 2bf6989a23e386c6d425420fcc57aa78751fe491d5ce10abdbb4ae6aacfe248f
  directory: npm-cache/@octokit/plugin-paginate-rest+@octokit/types
- kind: remote
  url: npm:@octokit/plugin-rest-endpoint-methods/-/plugin-rest-endpoint-methods-17.0.0.tgz
  ref: 338f607489b427532298089bbad73711c17faaaadae1467141c11dd2f41831bf
  directory: npm-cache/@octokit/plugin-rest-endpoint-methods
- kind: remote
  url: npm:@octokit/openapi-types/-/openapi-types-27.0.0.tgz
  ref: bdc132c5d4802ab1434f30ec051984358c779a64db7e357527db2c6eaca1ca35
  directory: npm-cache/@octokit/plugin-rest-endpoint-methods+@octokit/openapi-types
- kind: remote
  url: npm:@octokit/types/-/types-16.0.0.tgz
  ref: 2bf6989a23e386c6d425420fcc57aa78751fe491d5ce10abdbb4ae6aacfe248f
  directory: npm-cache/@octokit/plugin-rest-endpoint-methods+@octokit/types
- kind: remote
  url: npm:@octokit/request/-/request-10.0.16.tgz
  ref: 1e1c10fab3186c3be50201b4762c501abaee4f5b04b3d1288ae107df379b75a7
  directory: npm-cache/@octokit/request
- kind: remote
  url: npm:@octokit/request-error/-/request-error-7.1.2.tgz
  ref: 4155eb86b745a44d179e571ea35a5c3765cd95c80fb0191cf8be3fae10a1c8c7
  directory: npm-cache/@octokit/request-error
- kind: remote
  url: npm:@octokit/types/-/types-18.0.0.tgz
  ref: cb576d4daa5a75e23b7ea1937dab23ad51dc87f33cdd60a135c7e50901a06bd3
  directory: npm-cache/@octokit/types
- kind: remote
  url: npm:@oxc-project/types/-/types-0.149.0.tgz
  ref: 675c11afb28ffdc9e4247b0e4f005c967e51bf480b0989e41fde58aad948b503
  directory: npm-cache/@oxc-project/types
- kind: remote
  url: npm:@popperjs/core/-/core-2.11.8.tgz
  ref: 8e09bdfa912035668e62cea61321bce27cbd011b85672055db25d271bd63af49
  directory: npm-cache/@popperjs/core
- kind: remote
  url: npm:@rolldown/binding-linux-x64-gnu/-/binding-linux-x64-gnu-1.2.8.tgz
  ref: aad23689f6e4a7f828b662dbd2a5b58ec0f33c6964030abb2705545f9da8a13e
  directory: npm-cache/@rolldown/binding-linux-x64-gnu
- kind: remote
  url: npm:@rolldown/pluginutils/-/pluginutils-1.0.1.tgz
  ref: 13fcb3423d37f95a8e861c172e4b62fd24f22412be4e942087367242476e3400
  directory: npm-cache/@rolldown/pluginutils
- kind: remote
  url: npm:@vitejs/plugin-vue/-/plugin-vue-6.0.8.tgz
  ref: 9e9b75026de9ee3d1fe7d0733404d99d26e993e70c08049a0452b74058b3489d
  directory: npm-cache/@vitejs/plugin-vue
- kind: remote
  url: npm:@vue/compiler-core/-/compiler-core-3.5.42.tgz
  ref: 71ab1cbf458f9b3d19fd0bda10a65688feb580297a7386e0be04b242f7dc8fb1
  directory: npm-cache/@vue/compiler-core
- kind: remote
  url: npm:@vue/compiler-dom/-/compiler-dom-3.5.42.tgz
  ref: 0a850d3bee4fb7f6eb62c0dc2e8d433878fd0c620ca956a0c5f30c206da9d635
  directory: npm-cache/@vue/compiler-dom
- kind: remote
  url: npm:@vue/compiler-sfc/-/compiler-sfc-3.5.42.tgz
  ref: 8f0b2db7417d10291f18a8b6f9421ab1e901fb8327dbb0e8bd67b834182e5da1
  directory: npm-cache/@vue/compiler-sfc
- kind: remote
  url: npm:@vue/compiler-ssr/-/compiler-ssr-3.5.42.tgz
  ref: 46a449e0319e479b4bf606e77ac5c20a5cfc94218c50464b95e48ac486e74c8b
  directory: npm-cache/@vue/compiler-ssr
- kind: remote
  url: npm:@vue/devtools-api/-/devtools-api-6.6.4.tgz
  ref: 635ae91a183f141ae8d3dc82756859632a988946a947626721151fcdf8cfbcc7
  directory: npm-cache/@vue/devtools-api
- kind: remote
  url: npm:@vue/reactivity/-/reactivity-3.5.42.tgz
  ref: 6d2b0aff8390816f99b9160a757ce33ef2c883dc8d2e8bb92f67b76a0a36e31c
  directory: npm-cache/@vue/reactivity
- kind: remote
  url: npm:@vue/runtime-core/-/runtime-core-3.5.42.tgz
  ref: 693cc24ec3c0c6f2fc58d6866efc9a1d9ef9c340770a591c2d17be66d48a4f65
  directory: npm-cache/@vue/runtime-core
- kind: remote
  url: npm:@vue/runtime-dom/-/runtime-dom-3.5.42.tgz
  ref: 79af9d3e39d81eff56d37d3b87e3f3d2bfd29f6a88aaffa31cbd6505610d0200
  directory: npm-cache/@vue/runtime-dom
- kind: remote
  url: npm:@vue/server-renderer/-/server-renderer-3.5.42.tgz
  ref: 1329d4db3d9876c20cae7fe37db2bcbcf0eecb47a454d1358d8723b449a3b332
  directory: npm-cache/@vue/server-renderer
- kind: remote
  url: npm:@vue/shared/-/shared-3.5.42.tgz
  ref: 4dbc63013f3235c9355f7a1aa23aa0976d730e9f8ec054ade78352619ef17825
  directory: npm-cache/@vue/shared
- kind: remote
  url: npm:@zeit/schemas/-/schemas-2.36.0.tgz
  ref: 56e000d1e7459aca2a85c26418d5c14d73f14516306e0ca06c3fb67469c5f9c3
  directory: npm-cache/@zeit/schemas
- kind: remote
  url: npm:acorn/-/acorn-8.18.0.tgz
  ref: 0ad4c0f28f9bc5bb6f3eb879b4fd38265def6d7e1e5d61f96f78ee6a8a7be94a
  directory: npm-cache/acorn
- kind: remote
  url: npm:ajv/-/ajv-8.18.0.tgz
  ref: 522a6e330be5f537ca152618413b34e857ee8ff9e3f6a8ae17a2bffe788c9cc0
  directory: npm-cache/ajv
- kind: remote
  url: npm:ansi-align/-/ansi-align-3.0.1.tgz
  ref: 1caec5847bc1cfce57303170ac0db37f71d80c5c055ef006b8a50245a4a0f082
  directory: npm-cache/ansi-align
- kind: remote
  url: npm:ansi-regex/-/ansi-regex-5.0.1.tgz
  ref: 0e0eadcdaada805db5d85b53ad5cdca0760b996ee199ec9658e7b34aa6c8e0d9
  directory: npm-cache/ansi-align+ansi-regex
- kind: remote
  url: npm:emoji-regex/-/emoji-regex-8.0.0.tgz
  ref: b5ccd9fbfb08098eefbeb6b6b4b40db6db3acf9243e327e039925aa8661cb107
  directory: npm-cache/ansi-align+emoji-regex
- kind: remote
  url: npm:string-width/-/string-width-4.2.3.tgz
  ref: adbb4fb1b26e8069af99adff0079369c93f17cf887b91086691d671ddbd52934
  directory: npm-cache/ansi-align+string-width
- kind: remote
  url: npm:strip-ansi/-/strip-ansi-6.0.1.tgz
  ref: 9bdb75d0bff49f156dd8c3bcb0e06b3fa96c3d88ddd4c342a4345866a40c08ca
  directory: npm-cache/ansi-align+strip-ansi
- kind: remote
  url: npm:ansi-regex/-/ansi-regex-6.3.0.tgz
  ref: a370c58847035217626014ac6fce094a1420fdf0d033a68c2cf8fab77e1c6789
  directory: npm-cache/ansi-regex
- kind: remote
  url: npm:ansi-styles/-/ansi-styles-4.3.0.tgz
  ref: 2c539a46d85ab6033183997434d2d9a5ca2ceefc12b4db9022f564784cd7987f
  directory: npm-cache/ansi-styles
- kind: remote
  url: npm:arch/-/arch-2.2.0.tgz
  ref: 640df2b332b22678e8203618aaefdfdeae4db3a010a994d525b3332bd66ed67c
  directory: npm-cache/arch
- kind: remote
  url: npm:arg/-/arg-5.0.2.tgz
  ref: 29ba6d44f32304eac371359bc06eee8c0523593da9fe52e3bf604d015fc1f88d
  directory: npm-cache/arg
- kind: remote
  url: npm:balanced-match/-/balanced-match-1.0.2.tgz
  ref: d854f7abdd0c7a8120cf381e0ad5f972cbd0255f5d987424bd672c8c4fcebcc1
  directory: npm-cache/balanced-match
- kind: remote
  url: npm:before-after-hook/-/before-after-hook-4.0.0.tgz
  ref: 7546cc1a38c955c463617674d7b4f8bfea98b5e04cc468a501759a9ca9bad4f4
  directory: npm-cache/before-after-hook
- kind: remote
  url: npm:bootstrap/-/bootstrap-5.3.8.tgz
  ref: 8b02d4a7482e0f0a2b1da58f1c9c86830e96cc2f77f094f89e4681b19886bc38
  directory: npm-cache/bootstrap
- kind: remote
  url: npm:boxen/-/boxen-7.0.0.tgz
  ref: a493b42aefdb4f67e3771b203bb7f5368e80f9e6336f673eb2f0c2a4a98ad03a
  directory: npm-cache/boxen
- kind: remote
  url: npm:chalk/-/chalk-5.6.2.tgz
  ref: 94957715a483aa3b9db60c8f22d5498227d8025c407f982eef81e34f37574ffd
  directory: npm-cache/boxen+chalk
- kind: remote
  url: npm:brace-expansion/-/brace-expansion-1.1.18.tgz
  ref: a389b049d80469568280b906a8c6d210c7f7f1d2070d3e55cff9d59b526f69a4
  directory: npm-cache/brace-expansion
- kind: remote
  url: npm:bytes/-/bytes-3.1.2.tgz
  ref: 835e37ad5a40da45eaed6e32d99847627a15b2a4671741182521fe48dee3c581
  directory: npm-cache/bytes
- kind: remote
  url: npm:camelcase/-/camelcase-7.0.1.tgz
  ref: fec882a4af63b94edc4fd575b70a532b93b106fdc5c614155e039d16c671e87b
  directory: npm-cache/camelcase
- kind: remote
  url: npm:chalk/-/chalk-4.1.2.tgz
  ref: e84c643aa53e87ace6c3d368b3cddda24a2d1434a06b6dfbdb628ad2107df90a
  directory: npm-cache/chalk
- kind: remote
  url: npm:chalk-template/-/chalk-template-0.4.0.tgz
  ref: 5c51ad96c255ebc722a861999e41ab72dbf37abc5c6584d7704756a3dbaa1dca
  directory: npm-cache/chalk-template
- kind: remote
  url: npm:cli-boxes/-/cli-boxes-3.0.0.tgz
  ref: 6620935f35628b5d20a1b3270345928da11b02a72d37bbb0b1a09474f97b4f39
  directory: npm-cache/cli-boxes
- kind: remote
  url: npm:clipboardy/-/clipboardy-3.0.0.tgz
  ref: 35d4e3f7f1531048b364eac720419349067d7a95566621a0702d05d65b3a03dc
  directory: npm-cache/clipboardy
- kind: remote
  url: npm:color-convert/-/color-convert-2.0.1.tgz
  ref: 920fa43538c019a085dbbf04cb6f72cc337624e5f5217519f0e7b2ef784e7ce1
  directory: npm-cache/color-convert
- kind: remote
  url: npm:color-name/-/color-name-1.1.4.tgz
  ref: 507b7c4461e8eb941355af9a59e9a7e02cd0e7c6176b48d1809766344f3f1708
  directory: npm-cache/color-name
- kind: remote
  url: npm:compressible/-/compressible-2.0.18.tgz
  ref: a57b9d8e8224a68045384e59753cd35e455efe037e090b6ac465d30a022059d6
  directory: npm-cache/compressible
- kind: remote
  url: npm:compression/-/compression-1.8.1.tgz
  ref: 871674d45b53482fae81687f547e4c677c5c637eaa066ec8c412178b549dd5d5
  directory: npm-cache/compression
- kind: remote
  url: npm:concat-map/-/concat-map-0.0.1.tgz
  ref: 35902dd620cf0058c49ea614120f18a889d984269a90381b7622e79c2cfe4261
  directory: npm-cache/concat-map
- kind: remote
  url: npm:content-disposition/-/content-disposition-0.5.2.tgz
  ref: 8d3dc84ba5e21d73703dbb3ae74f5a44cd1daa15a86c519470f5b6c76d9a23d2
  directory: npm-cache/content-disposition
- kind: remote
  url: npm:content-type/-/content-type-3.1.0.tgz
  ref: f14493984dfcc83a607aded7cb5131d4650f74297fb6cad1e958fb51496e6aa9
  directory: npm-cache/content-type
- kind: remote
  url: npm:cross-spawn/-/cross-spawn-7.0.6.tgz
  ref: 188c320cdc413adfec03098fda72af7a9b02152ba13d3a8f87f172d93ced38ea
  directory: npm-cache/cross-spawn
- kind: remote
  url: npm:csstype/-/csstype-3.2.3.tgz
  ref: f3501f8ee1c73f7568fecb22c11231162c0467e59262461da5579519307427a3
  directory: npm-cache/csstype
- kind: remote
  url: npm:date-fns/-/date-fns-4.4.0.tgz
  ref: eb106d1e9276213d6144b221c103e4abb7d92186734f7505f5a3860427b41a06
  directory: npm-cache/date-fns
- kind: remote
  url: npm:debug/-/debug-2.6.9.tgz
  ref: 34ae48c66698f1f81e2a2e6e322f34e8a88b0986a3fa7b74bb5ea14c0edb1c98
  directory: npm-cache/debug
- kind: remote
  url: npm:deep-extend/-/deep-extend-0.6.0.tgz
  ref: 0dcc5f34920c23f5da2916d1d42e53ae5574913dfb78c406902b7189cf0b1386
  directory: npm-cache/deep-extend
- kind: remote
  url: npm:detect-libc/-/detect-libc-2.1.2.tgz
  ref: 270dec0fc06cff86481da8af2dd8f18dee6b602790b14ef0e1c2c18d7da39427
  directory: npm-cache/detect-libc
- kind: remote
  url: npm:eastasianwidth/-/eastasianwidth-0.2.0.tgz
  ref: eccfa12bbda71f9f8e09de7ad1a4e554369a6b4d43d7f86085e85055a8694c27
  directory: npm-cache/eastasianwidth
- kind: remote
  url: npm:ejs/-/ejs-6.0.1.tgz
  ref: 53505c425811a1b999a8815ed3dbdffeae40ccd44f76e41cff5b886f064c5aa9
  directory: npm-cache/ejs
- kind: remote
  url: npm:emoji-regex/-/emoji-regex-9.2.2.tgz
  ref: 1dc78dfa80b23abd0ca36501eaa3241ce1440c2478b2a9da20718a26bc67ae7e
  directory: npm-cache/emoji-regex
- kind: remote
  url: npm:entities/-/entities-7.0.1.tgz
  ref: 554b7e2a79fa9eda0439714011fa42d77c6829842faa91e022070015bfd483a0
  directory: npm-cache/entities
- kind: remote
  url: npm:estree-walker/-/estree-walker-2.0.2.tgz
  ref: 302931e539a9c5568d56634119290c4df9a7bde64a2f2dbc646d6013e3b03c58
  directory: npm-cache/estree-walker
- kind: remote
  url: npm:execa/-/execa-5.1.1.tgz
  ref: 6fdd821f7b8d62867017c9729c362de3992c607fb59bcf8c95d96bc9d0196cf3
  directory: npm-cache/execa
- kind: remote
  url: npm:fast-deep-equal/-/fast-deep-equal-3.1.3.tgz
  ref: b019a0980f27638dc3f85836b0e478f188e00d7a6e5852c0819fa86f56e47b8f
  directory: npm-cache/fast-deep-equal
- kind: remote
  url: npm:fast-uri/-/fast-uri-3.1.7.tgz
  ref: 3fa380284be4ecbf471c1dbb8c5da6f517c95f54279f88c2037985d03fdc6d92
  directory: npm-cache/fast-uri
- kind: remote
  url: npm:fdir/-/fdir-6.5.0.tgz
  ref: 241ddcd9f31e2a1fca405326017dbb8333ce174198e887f0f96387c29f0d365e
  directory: npm-cache/fdir
- kind: remote
  url: npm:get-stream/-/get-stream-6.0.1.tgz
  ref: 932b374872f6626198963d6fba7f93164bd6b4f12aad4ebcd16b49717be51622
  directory: npm-cache/get-stream
- kind: remote
  url: npm:has-flag/-/has-flag-4.0.0.tgz
  ref: 77a7eb1411d927bb8a5ca7069dbe168886d63c88f446f0b81500a2cf23ddb5b1
  directory: npm-cache/has-flag
- kind: remote
  url: npm:human-signals/-/human-signals-2.1.0.tgz
  ref: bef9e69fde224e067907418f9e01218fda00bdea4101c33b05b56046f42936b8
  directory: npm-cache/human-signals
- kind: remote
  url: npm:ini/-/ini-1.3.8.tgz
  ref: fd9e1145104d8594ba4ee70596feecb2fe2957f998dc18a2a643e858ee12695a
  directory: npm-cache/ini
- kind: remote
  url: npm:is-docker/-/is-docker-2.2.1.tgz
  ref: 4816d000f42fb8bbe0eba6ba9a233174e1c8b806e1863ae4121e9bc536eb41ac
  directory: npm-cache/is-docker
- kind: remote
  url: npm:is-fullwidth-code-point/-/is-fullwidth-code-point-3.0.0.tgz
  ref: 6f415dae5dc6070f1b42daee6165eab941a97101982305facc8bafdaf300bc4a
  directory: npm-cache/is-fullwidth-code-point
- kind: remote
  url: npm:is-port-reachable/-/is-port-reachable-4.0.0.tgz
  ref: 3459a0a985749ad7a8c61876704285c4364cacc8f6909062a3b79a2739513d14
  directory: npm-cache/is-port-reachable
- kind: remote
  url: npm:is-stream/-/is-stream-2.0.1.tgz
  ref: 3501ff72a20b78f1a2170a4982d82d9a71d16b99a935bec9787f1c486d61b6d7
  directory: npm-cache/is-stream
- kind: remote
  url: npm:is-wsl/-/is-wsl-2.2.0.tgz
  ref: 8c79cc7a7f393fbdc802a52f9c2cfea9e2d5630584c570e5c10028c252657438
  directory: npm-cache/is-wsl
- kind: remote
  url: npm:isexe/-/isexe-2.0.0.tgz
  ref: 47cfe872e088e28c53b736fef305324b57cc1cfc9f72a9b0f769f92731cb8359
  directory: npm-cache/isexe
- kind: remote
  url: npm:json-schema-traverse/-/json-schema-traverse-1.0.0.tgz
  ref: 023222622df29fc274bde5d3590e47aa1d4a8e3c1d6e2aba029948ed79799b21
  directory: npm-cache/json-schema-traverse
- kind: remote
  url: npm:json-with-bigint/-/json-with-bigint-3.5.12.tgz
  ref: 608af3ce68ceba88a6cec4cdbd2fb35f1ac219a3b038f995344d0881b73b86ae
  directory: npm-cache/json-with-bigint
- kind: remote
  url: npm:lightningcss/-/lightningcss-1.33.0.tgz
  ref: d492f4278bb7234ceaa3c2638ef944e108ea17a23db7c6a2367c14fa725598cf
  directory: npm-cache/lightningcss
- kind: remote
  url: npm:lightningcss-linux-x64-gnu/-/lightningcss-linux-x64-gnu-1.33.0.tgz
  ref: fd485dfd57082c4ef864dd867fa87fd8e1a9b5d58ee85c2b76e28e42c8f3e1d3
  directory: npm-cache/lightningcss-linux-x64-gnu
- kind: remote
  url: npm:magic-string/-/magic-string-0.30.21.tgz
  ref: fa49762567dca44e8ccf327f365d250e04c482bf7a4ed0ae7d03659b09ac656f
  directory: npm-cache/magic-string
- kind: remote
  url: npm:marked/-/marked-18.0.12.tgz
  ref: 50f7134d0f110b3db6137ac269e6a45a79b3f8cf2b902c363f4c7dd5e2afece7
  directory: npm-cache/marked
- kind: remote
  url: npm:merge-stream/-/merge-stream-2.0.0.tgz
  ref: 24c3be9bb27065e67519a480da43b251c8a0de6def1de79c3c22e96dd597764e
  directory: npm-cache/merge-stream
- kind: remote
  url: npm:mime-db/-/mime-db-1.54.0.tgz
  ref: 2b21054e65d0eabd58c5002d2713e968dd47b15700bfed4b7281a344ded1c420
  directory: npm-cache/mime-db
- kind: remote
  url: npm:mime-types/-/mime-types-2.1.18.tgz
  ref: aea571e6a1f2b6b42fea40e670c704883639928e15d6ff8961e832dfbee474b4
  directory: npm-cache/mime-types
- kind: remote
  url: npm:mime-db/-/mime-db-1.33.0.tgz
  ref: 937420f33b7c3beccba66e48d8b3a48a02d5b8006478a94c54a9a4d0cfbc9559
  directory: npm-cache/mime-types+mime-db
- kind: remote
  url: npm:mimic-fn/-/mimic-fn-2.1.0.tgz
  ref: ea705c261486c4ef2a8c936b159c86ad1d7451d7afc7b7f97cc2d1805c0466bf
  directory: npm-cache/mimic-fn
- kind: remote
  url: npm:minimatch/-/minimatch-3.1.5.tgz
  ref: d81817ecf72de3c8c5d3724407752d943c9e1a42af5c437d9cb923be8a72c648
  directory: npm-cache/minimatch
- kind: remote
  url: npm:minimist/-/minimist-1.2.8.tgz
  ref: 350a76c115b393c19d24654834261e5dc9f0e8cc5e08f3937fa80140f3e4ce83
  directory: npm-cache/minimist
- kind: remote
  url: npm:ms/-/ms-2.0.0.tgz
  ref: 362152ab8864181fc3359a3c440eec58ce3e18f773b0dde4d88a84fe13d73ecb
  directory: npm-cache/ms
- kind: remote
  url: npm:nanoid/-/nanoid-3.3.19.tgz
  ref: 4e371b71e3d5081fa0052356d5c1904e7a60e049864c26f0724cfd32dc303849
  directory: npm-cache/nanoid
- kind: remote
  url: npm:negotiator/-/negotiator-0.6.4.tgz
  ref: 8fc72d4030ac7b0d4c51933a19224d72bebab8d51da196cb863f754cd772b210
  directory: npm-cache/negotiator
- kind: remote
  url: npm:npm-run-path/-/npm-run-path-4.0.1.tgz
  ref: d2fc2934a397c337eacddb6f03e08255cd948bdd011fd473ef351cde4b8e1084
  directory: npm-cache/npm-run-path
- kind: remote
  url: npm:on-headers/-/on-headers-1.1.0.tgz
  ref: 2721477949965442f4229652bb79cc252fc5074458c40adfef12d933f156c224
  directory: npm-cache/on-headers
- kind: remote
  url: npm:onetime/-/onetime-5.1.2.tgz
  ref: f059b2ea801cb7b253c4613f43d96cd56ae8dda56faa0999539aa1795725aacd
  directory: npm-cache/onetime
- kind: remote
  url: npm:path-is-inside/-/path-is-inside-1.0.2.tgz
  ref: 88ef3e87ca1c89673a00c9a1ef3a2b0ebd7248f9911d2183527fcf7215a24d9d
  directory: npm-cache/path-is-inside
- kind: remote
  url: npm:path-key/-/path-key-3.1.1.tgz
  ref: 4b8999acb914830edcd3c5b8fec632b32c6bc759ac3edc86336f5a9e08ba7b92
  directory: npm-cache/path-key
- kind: remote
  url: npm:path-to-regexp/-/path-to-regexp-3.3.0.tgz
  ref: 99d8710a712a94d340257717fd5590f8f500af00afbc8ad710ae31fca6acb1e5
  directory: npm-cache/path-to-regexp
- kind: remote
  url: npm:picocolors/-/picocolors-1.1.1.tgz
  ref: d3aedb2807967b7eb37fd11b03b7e3701e725af79c650d0812ff7213f8f882d9
  directory: npm-cache/picocolors
- kind: remote
  url: npm:picomatch/-/picomatch-4.0.7.tgz
  ref: 697b463be3cdbd9ffc8f4194fd5019a69ddf95875fb703d78b2b115cc9e740a8
  directory: npm-cache/picomatch
- kind: remote
  url: npm:postcss/-/postcss-8.5.28.tgz
  ref: f63d6d9bce28989cd083add85af717c0264e44323d35c909ae99ac934e9641a6
  directory: npm-cache/postcss
- kind: remote
  url: npm:range-parser/-/range-parser-1.2.0.tgz
  ref: 80adc87883e7f01f26ec747d4bca098037469483e34c31a896d29f414f807c55
  directory: npm-cache/range-parser
- kind: remote
  url: npm:rc/-/rc-1.2.8.tgz
  ref: 03a5fae485203eb424dd3e9b1c4cf9ce3d04c03b154cb4fb6604497815cae93b
  directory: npm-cache/rc
- kind: remote
  url: npm:registry-auth-token/-/registry-auth-token-3.3.2.tgz
  ref: ab27151f84a0bfb9467fd6b3d188475f64cb7e43d34ce8789a44c73dec69e603
  directory: npm-cache/registry-auth-token
- kind: remote
  url: npm:registry-url/-/registry-url-3.1.0.tgz
  ref: 6eda4369ded595f02eadc22c9d229e0d77289b406385373073df21c6c2c10a9a
  directory: npm-cache/registry-url
- kind: remote
  url: npm:require-from-string/-/require-from-string-2.0.2.tgz
  ref: cb694a4965908f7775a0c757f00cf4e624d193cd71d77988fbcca0f597b88d82
  directory: npm-cache/require-from-string
- kind: remote
  url: npm:rolldown/-/rolldown-1.2.8.tgz
  ref: a03ed66af9a957ff27ac56703c9bdce8403e4012d936cb3ab9567010c6965cff
  directory: npm-cache/rolldown
- kind: remote
  url: npm:safe-buffer/-/safe-buffer-5.2.1.tgz
  ref: 5d181804516c4a693a384272a7bd0e42d17e0d4b301ccfbe408669ccafdcb3e8
  directory: npm-cache/safe-buffer
- kind: remote
  url: npm:semver/-/semver-7.8.5.tgz
  ref: d85045d4300d7d57c891336b95df532e73f34c22ffcd222452b6d08b9d127d5d
  directory: npm-cache/semver
- kind: remote
  url: npm:serve/-/serve-14.2.6.tgz
  ref: 126b5ec79d81a85307ebd1953084526ae181c203276cf64b961a7bee31cb7b81
  directory: npm-cache/serve
- kind: remote
  url: npm:serve-handler/-/serve-handler-6.1.7.tgz
  ref: 694488126930efc45e084cb8cc23f08b47b5af2a251129acdb27ed6d7823f11f
  directory: npm-cache/serve-handler
- kind: remote
  url: npm:bytes/-/bytes-3.0.0.tgz
  ref: 67792a7835e3bd2a584307ece4432f21d4bcad19e248957164e41781204c54e5
  directory: npm-cache/serve-handler+bytes
- kind: remote
  url: npm:chalk/-/chalk-5.0.1.tgz
  ref: fe70f9192a7bec70cd143c082faf12e4f6d2fbc81e7d692e6deda222bf34ff1e
  directory: npm-cache/serve+chalk
- kind: remote
  url: npm:shebang-command/-/shebang-command-2.0.0.tgz
  ref: 9acba5bd18a51e9cdf5898380e4df63f803e1844def64ae1a46f88cff86d556e
  directory: npm-cache/shebang-command
- kind: remote
  url: npm:shebang-regex/-/shebang-regex-3.0.0.tgz
  ref: fedbabaa6db26c6be0183f82777dfa852d59a62f8885de93bd32ebc28758958f
  directory: npm-cache/shebang-regex
- kind: remote
  url: npm:signal-exit/-/signal-exit-3.0.7.tgz
  ref: 439623fa6aab91600615ec757eaa137fcab40d3b35dda38df7444c15678f20a8
  directory: npm-cache/signal-exit
- kind: remote
  url: npm:source-map-js/-/source-map-js-1.2.1.tgz
  ref: f126a6f9fca487a43219d8cb8c3a955279187a966119d548eb5cd47e999d4853
  directory: npm-cache/source-map-js
- kind: remote
  url: npm:string-width/-/string-width-5.1.2.tgz
  ref: 410911a1bdcb8aa0825dce92f74bf749fc08ddaa95b9be7dcbe795436014f437
  directory: npm-cache/string-width
- kind: remote
  url: npm:strip-ansi/-/strip-ansi-7.2.0.tgz
  ref: 2fa01de86a5022ef32773abbc4e84a53a1c5d31f5a5cbf03ed2575f10408543f
  directory: npm-cache/strip-ansi
- kind: remote
  url: npm:strip-final-newline/-/strip-final-newline-2.0.0.tgz
  ref: 691ffb2c808d6f64d02565f0e8e1e1cd25eace1e32c065e93d6c1aa24e2b0075
  directory: npm-cache/strip-final-newline
- kind: remote
  url: npm:strip-json-comments/-/strip-json-comments-2.0.1.tgz
  ref: dbe45febaf1bf7265c25733242bc0e7ac38b632db6a8e19f0341af4770425899
  directory: npm-cache/strip-json-comments
- kind: remote
  url: npm:supports-color/-/supports-color-7.2.0.tgz
  ref: f16acafd1634624e60c24a5538004c4e168c82607f10dbe28395e9df3e7d5e4a
  directory: npm-cache/supports-color
- kind: remote
  url: npm:tinyglobby/-/tinyglobby-0.2.17.tgz
  ref: afb4afae9175f8b873ac13e1d21cea0997a0bcb40c3598613a834490058cb562
  directory: npm-cache/tinyglobby
- kind: remote
  url: npm:tunnel/-/tunnel-0.0.6.tgz
  ref: 24f765728141836f8c34f32997f0b3cf3cbab6cf382bb46501adc68355ba7d4d
  directory: npm-cache/tunnel
- kind: remote
  url: npm:type-fest/-/type-fest-2.19.0.tgz
  ref: 5d84c39cfa01071c543b53cab37ac228733c3e22180d0a6eba25b74d359f41ab
  directory: npm-cache/type-fest
- kind: remote
  url: npm:undici/-/undici-6.28.1.tgz
  ref: e18191aac9c0ff43dac7fe9b10b7041a22d07addb7b66a6e8ac14a52a5b69b74
  directory: npm-cache/undici
- kind: remote
  url: npm:universal-user-agent/-/universal-user-agent-7.0.3.tgz
  ref: fbcd90a2c231d06731ddc015a5213961bff28f224e0459ed986c26870cb18001
  directory: npm-cache/universal-user-agent
- kind: remote
  url: npm:unplugin/-/unplugin-1.16.1.tgz
  ref: 38572c8cf787c93550b229e2ec8b78382454d43adca0fa68d1632970561ac147
  directory: npm-cache/unplugin
- kind: remote
  url: npm:update-check/-/update-check-1.5.4.tgz
  ref: 42d46df326b1744f87bfcde9e3666ff6ea842c7f8ec8f032cd248417a4211f68
  directory: npm-cache/update-check
- kind: remote
  url: npm:vary/-/vary-1.1.2.tgz
  ref: 7378860671377a35e7a443ecfdca0745cfd066f595c90d581b827defea246e71
  directory: npm-cache/vary
- kind: remote
  url: npm:vite/-/vite-8.3.0.tgz
  ref: 8341c0e40cf1700c68998ce5e7b1c715b9f89d700abf6c41f5d8af067a270a72
  directory: npm-cache/vite
- kind: remote
  url: npm:vite-plugin-ejs/-/vite-plugin-ejs-2.0.0.tgz
  ref: e6ea66cd67ade2e00a74198a1260961387b8220dbac2ea949b81513d4e528d77
  directory: npm-cache/vite-plugin-ejs
- kind: remote
  url: npm:vue/-/vue-3.5.42.tgz
  ref: f0eba09abfc441bc0108b44259376d6857fede9b0adf5d408e8807d5b4b49d6b
  directory: npm-cache/vue
- kind: remote
  url: npm:vue-i18n/-/vue-i18n-11.4.10.tgz
  ref: 4530c2ba874bf8edbfa14f1964e8c6c2118e88c28a9e49c91b9a1eb6eaf8cb1d
  directory: npm-cache/vue-i18n
- kind: remote
  url: npm:vue3-simple-icons/-/vue3-simple-icons-16.10.0.tgz
  ref: 448858b1c2b50ccb54531238a3b0fa4b0d864db9a71e704dac5d9336e8132e7a
  directory: npm-cache/vue3-simple-icons
- kind: remote
  url: npm:webpack-virtual-modules/-/webpack-virtual-modules-0.6.2.tgz
  ref: 9506996a90d4cf9ed547a0459884e4eb8e391e6b9512f23d137feafe697ab719
  directory: npm-cache/webpack-virtual-modules
- kind: remote
  url: npm:which/-/which-2.0.2.tgz
  ref: a13adf5fddeb769655edce551e81fbb11904b9c9be76d95e41da8c4c499d4edc
  directory: npm-cache/which
- kind: remote
  url: npm:widest-line/-/widest-line-4.0.1.tgz
  ref: a19e9678283268e32d4e15b781f0270cc600938493885389c8481c0a7c681133
  directory: npm-cache/widest-line
- kind: remote
  url: npm:wrap-ansi/-/wrap-ansi-8.1.0.tgz
  ref: f71b2b97bac28dec5d71ce0b7d205c2800ebd4b7f7f50eaee5cb79221eb4ac6d
  directory: npm-cache/wrap-ansi
- kind: remote
  url: npm:ansi-styles/-/ansi-styles-6.2.3.tgz
  ref: e939cf5138d7a5d4e34100acd0153577b2953305931157a1cfe9faa56383911b
  directory: npm-cache/wrap-ansi+ansi-styles
- kind: remote
  url: npm:zod/-/zod-3.25.76.tgz
  ref: 9e1f1a05f0dd0c1dab64ee91ceb9bf55cd44d35368c70edda80a2fdc70a88377
  directory: npm-cache/zod
# END generated
