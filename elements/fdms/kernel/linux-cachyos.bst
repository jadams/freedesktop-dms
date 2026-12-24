# CachyOS kernel (linux-cachyos) built from source.
#
# Overrides freedesktop-sdk.bst:components/linux.bst (see elements/freedesktop-sdk.bst)
# and follows that element's layout, so the rest of the GNOME OS pipeline
# (module signing with our key in gnome-build-meta.bst:gnomeos/initramfs/signed-modules.bst, the
# UKI, kernel-devel, nvidia kernel-open) works unchanged.
#
# Configuration, in order:
#  1. config-cachyos: CachyOS's config (linux-cachyos/config, downloaded at
#     the linux-cachyos commit utils/bump-cachyos.py follows)
#  2. cachyos-config.sh: the PKGBUILD's prepare() options (ThinLTO,
#     x86-64-v3, 1000 Hz, ...)
#  3. fdsdk-config.sh: what freedesktop-sdk / GNOME OS require (downloaded
#     from freedesktop-sdk at the commit of our junction, MIT), incl. module
#     signing via /keys/linux-module-cert.crt
#  4. fdms-config.sh: freedesktop-dms tweaks
#
# Built with Clang/LLVM like CachyOS; out-of-tree modules (nvidia kernel-open)
# must be built with LLVM=1 too.
kind: make

sources:
- kind: tar
  url: github_files:CachyOS/linux/releases/download/cachyos-7.3.10-1/cachyos-7.3.10-1.tar.gz
  ref: b894c1f27a8698f5679a2e2b92f5cba5474be528d4511257f7e09dbef83d978a
# linux-cachyos/config (moved by utils/bump-cachyos.py)
- kind: remote
  url: github_files:CachyOS/linux-cachyos/raw/710dbc14993dfc7f4f643fa0b0bf270d0e792cd9/linux-cachyos/config
  filename: config-cachyos
  ref: 32b3c2004bf8640a1a280f0ceeab7a434765eb4d246cb81911ecff112dde6f50
- kind: local
  path: files/fdms/kernel/cachyos-config.sh
# freedesktop-sdk's files/linux/, at the commit of elements/freedesktop-sdk.bst
# (moved by .github/scripts/update-gnome-build-meta.sh)
- kind: remote
  url: gitlab:freedesktop-sdk/freedesktop-sdk/-/raw/c5c56bafc5ffd18a979e91622533d0b6bc1b9406/files/linux/config-utils.sh
  filename: config-utils.sh
  ref: 57bc5f42296f07af6e64bbeb9d699c991ae66ddea7a8e5c8f3b45970db98923b
- kind: remote
  url: gitlab:freedesktop-sdk/freedesktop-sdk/-/raw/c5c56bafc5ffd18a979e91622533d0b6bc1b9406/files/linux/fdsdk-config.sh
  filename: fdsdk-config.sh
  ref: 6f3ea8d4c9e2b95b244accc5f086778e038b4cfb7aecccfaff3fe6d0505f8dca
- kind: local
  path: files/fdms/kernel/fdms-config.sh

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
# recc: compiler calls go through recc (see the recc option below)
- gnome-build-meta.bst:buildsystems/recc-wrapper.bst
- freedesktop-sdk.bst:components/bison.bst
- freedesktop-sdk.bst:components/cpio.bst
- freedesktop-sdk.bst:components/flex.bst
- freedesktop-sdk.bst:components/bc.bst
- freedesktop-sdk.bst:components/gzip.bst
- filename: freedesktop-sdk.bst:components/llvm.bst
  # recc's cache entries are keyed on the compiler (recc-wrapper needs it)
  config:
    digest-environment: RECC_REMOTE_PLATFORM_chrootRootDigest
- freedesktop-sdk.bst:components/pahole.bst
- freedesktop-sdk.bst:components/python3.bst
- freedesktop-sdk.bst:components/rsync.bst
- freedesktop-sdk.bst:components/rust.bst
- freedesktop-sdk.bst:components/rust-bindgen.bst
- freedesktop-sdk.bst:components/rust-src.bst
- freedesktop-sdk.bst:components/util-linux.bst
- freedesktop-sdk.bst:components/zstd.bst
- filename: freedesktop-sdk.bst:components/linux-module-cert.bst
  strict: true

environment:
  ARCH: x86_64
  LLVM: '1'
  LLVM_IAS: '1'
  KBUILD_BUILD_TIMESTAMP: 'Thu Nov 10 15:00:00 UTC 2011'
  KBUILD_BUILD_USER: 'freedesktop-dms'
  KBUILD_BUILD_HOST: 'buildstream'
  MAXJOBS: "%{max-jobs}"

environment-nocache:
- MAXJOBS

# With the project option recc (passthrough by default), each compiler call's
# result is cached in the action cache of remote-execution in the user
# configuration, so a kernel update only recompiles the files that changed.
# gnome-build-meta's include/recc.yml, which project.conf uses, follows the
# junction's recc option (always passthrough), so the kernel sets its own.
# The RECC_ variables are not part of the cache key (environment-nocache);
# the sandbox setting is, so it is the same for every value of the option
# and builds with and without recc share the kernel.
sandbox:
  remote-apis-socket:
    path: /tmp/casd.sock
    action-cache-enable-update: true

(?):
- recc == "cache-only":
    environment:
      RECC_PASSTHROUGH: ''
      RECC_CACHE_ONLY: 'true'
- recc == "upload-local-build":
    environment:
      RECC_PASSTHROUGH: ''
      RECC_CACHE_ONLY: 'true'
      RECC_CACHE_UPLOAD_LOCAL_BUILD: 'true'

variables:
  bootdir: /boot
  src-arch: x86
  image-name: '$(make -s image_name)'
  optimize-debug: False
  # Kernel modules and vmlinux are handled by the kernel build itself
  strip-binaries: ''
  compress-debug-sections: ''

config:
  configure-commands:
  - |
    # Same localversion files as the PKGBUILD: 7.3.10-1-cachyos
    echo "-1" > localversion.10-pkgrel
    echo "-cachyos" > localversion.20-pkgname
    cp config-cachyos .config

  - |
    bash ./cachyos-config.sh
    make -j1 olddefconfig

  - |
    . ./config-utils.sh
    rm -f expected-configs
    . ./fdsdk-config.sh x86_64

  - |
    bash ./fdms-config.sh
    make -j1 olddefconfig

  - |
    . ./config-utils.sh

    # MMC_VUB300: removed in Linux 7.4, but the freedesktop-sdk our junction
    # pins still expects it. Drop the filter once its fdsdk-config.sh does not.
    missing_configs=0
    for config in $(grep -vx MMC_VUB300 expected-configs) CACHY LTO_CLANG_THIN CC_IS_CLANG HZ_1000 MODULE_SIG; do
      if ! has "${config}"; then
        echo "Missing ${config}" 1>&2
        missing_configs=1
      fi
    done
    [ "$(scripts/config -s X86_64_VERSION)" = 3 ] || { echo "X86_64_VERSION is not 3" 1>&2; missing_configs=1; }
    ! has MODULE_COMPRESS || { echo "MODULE_COMPRESS must be off" 1>&2; missing_configs=1; }
    [ "${missing_configs}" = 0 ]

    make -s kernelrelease

  install-commands:
  - |
    release=$(make -s kernelrelease)
    install -Dm644 "%{image-name}" "%{install-root}%{indep-libdir}/modules/${release}/vmlinuz"
    install -Dm644 vmlinux "%{install-root}%{indep-libdir}/modules/${release}/vmlinux"
    install -Dm644 System.map "%{install-root}%{indep-libdir}/modules/${release}/System.map"
    install -Dm644 .config "%{install-root}%{indep-libdir}/modules/${release}/config"
    make -j1 INSTALL_MOD_PATH="%{install-root}%{prefix}" INSTALL_MOD_STRIP=1 modules_install

  - |
    release=$(make -s kernelrelease)
    targetdir="%{install-root}%{prefix}/src/linux-${release}"

    rm "%{install-root}%{indep-libdir}/modules/${release}"/build

    to_copy=(
      Makefile
      Module.symvers
      .config
      "arch/%{src-arch}/include"
      "arch/%{src-arch}/Makefile"
      scripts
      include
    )
    if [ "$(scripts/config -s OBJTOOL)" = y ]; then
      to_copy+=(tools/objtool/objtool)
    fi
    for file in "${to_copy[@]}"
    do
      targetfile="${targetdir}/${file}"
      dir="$(dirname "${targetfile}")"
      [ -d "${dir}" ] || install -d "${dir}"
      cp -aT "${file}" "${targetfile}"
    done

    ln -sr "${targetdir}" "%{install-root}%{indep-libdir}/modules/${release}/build"

public:
  bst:
    split-rules:
      devel:
        (>):
        - '%{indep-libdir}/modules/*/System.map'
      debug:
        (>):
        - '%{indep-libdir}/modules/*/vmlinux'
    overlap-whitelist:
    - "%{project_licensedir}"
    - "%{project_licensedir}/**"
