# Aurora Silicon kernel (aurora-silicon/linux) built from source for Apple Silicon
# (aarch64, 16 KiB pages, Rust "aurora" GPU driver, formerly drm/asahi, Apple DCP display).
#
# Overrides freedesktop-sdk.bst:components/linux.bst on aarch64 (see
# elements/gnome-build-meta.bst) and follows that element's layout so module
# signing, initramfs generation, UKI creation and kernel-devel work unchanged.
#
# Configuration, in order:
#  1. make defconfig (arm64 baseline)
#  2. fdsdk-config.sh aarch64: what freedesktop-sdk / GNOME OS require
#     (EROFS, dm-verity, Btrfs, AppArmor, module signing via
#     /keys/linux-module-cert.crt, Rust)
#  3. arch/arm64/configs/asahi.config: 16K pages + Apple Silicon SoC/GPU/DCP/
#     NVMe/USB-C/Wi-Fi/BT/audio/SMC drivers
#  4. local tweaks (plain .ko for signed-modules.bst, no default hostname,
#     freedesktop-sdk's LSM list)
kind: make

sources:
- kind: git_repo
  url: github:aurora-silicon/linux.git
  track: aurora-7.*
  ref: aurora-7.3.0-beta3.1-0-g461837dc60917e21843ca9e27cdceb3bd1bb6315
# freedesktop-sdk's files/linux/, at the commit of elements/freedesktop-sdk.bst
- kind: remote
  url: gitlab:freedesktop-sdk/freedesktop-sdk/-/raw/c5c56bafc5ffd18a979e91622533d0b6bc1b9406/files/linux/config-utils.sh
  filename: config-utils.sh
  ref: 57bc5f42296f07af6e64bbeb9d699c991ae66ddea7a8e5c8f3b45970db98923b
- kind: remote
  url: gitlab:freedesktop-sdk/freedesktop-sdk/-/raw/c5c56bafc5ffd18a979e91622533d0b6bc1b9406/files/linux/fdsdk-config.sh
  filename: fdsdk-config.sh
  ref: 6f3ea8d4c9e2b95b244accc5f086778e038b4cfb7aecccfaff3fe6d0505f8dca

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- gnome-build-meta.bst:buildsystems/recc-wrapper.bst
- freedesktop-sdk.bst:components/bison.bst
- freedesktop-sdk.bst:components/cpio.bst
- freedesktop-sdk.bst:components/flex.bst
- freedesktop-sdk.bst:components/bc.bst
- freedesktop-sdk.bst:components/gzip.bst
- filename: freedesktop-sdk.bst:components/llvm.bst
  config:
    digest-environment: RECC_REMOTE_PLATFORM_chrootRootDigest
- freedesktop-sdk.bst:components/pahole.bst
- freedesktop-sdk.bst:components/python3.bst
- freedesktop-sdk.bst:components/rsync.bst
- freedesktop-sdk.bst:components/rust.bst
- fdms/kernel/rust-bindgen-aurora.bst
- freedesktop-sdk.bst:components/rust-src.bst
- freedesktop-sdk.bst:components/util-linux.bst
- freedesktop-sdk.bst:components/zstd.bst
- filename: freedesktop-sdk.bst:components/linux-module-cert.bst
  strict: true

environment:
  ARCH: arm64
  LLVM: '1'
  LLVM_IAS: '1'
  KBUILD_BUILD_TIMESTAMP: 'Thu Nov 10 15:00:00 UTC 2011'
  KBUILD_BUILD_USER: 'freedesktop-dms'
  KBUILD_BUILD_HOST: 'buildstream'
  MAXJOBS: "%{max-jobs}"

environment-nocache:
- MAXJOBS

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
  src-arch: arm64
  image-name: '$(make -s image_name)'
  optimize-debug: False
  strip-binaries: ''
  compress-debug-sections: ''

config:
  configure-commands:
  - |
    make rustavailable
    echo "-aurora" > localversion.10-pkgname
    make defconfig

  - |
    . ./config-utils.sh
    rm -f expected-configs
    . ./fdsdk-config.sh aarch64

  - |
    lsm=$(scripts/config -s LSM)
    # Apply the kernel's 16K-page and Apple Silicon config fragment on top
    scripts/kconfig/merge_config.sh -m .config arch/arm64/configs/asahi.config
    # fdsdk-config.sh sets CRYPTO_ECDSA=m, which causes lockdown=integrity to
    # reject ecc.ko before the compiled-in ECDSA X.509 MODULES/SYSEXT keys
    # load (breaking all signed .ko module loading). Keep both built-in.
    scripts/config -e CRYPTO_ECDSA -e CRYPTO_ECC
    # asahi.config would start SELinux: keep freedesktop-sdk's list
    scripts/config --set-str LSM "${lsm}"
    # signed-modules.bst expects plain .ko files before signing and zstd-compressing
    scripts/config -d MODULE_COMPRESS -d MODULE_COMPRESS_ALL
    # Keep DEFAULT_HOSTNAME unset so systemd applies os-release's hostname
    scripts/config --set-str DEFAULT_HOSTNAME "(none)"
    scripts/config --set-str LOCALVERSION "" -d LOCALVERSION_AUTO
    scripts/config -d DEBUG_INFO_DWARF5 -d DEBUG_INFO_DWARF4
    make -j1 olddefconfig

  - |
    . ./config-utils.sh

    missing_configs=0
    for config in $(cat expected-configs) ARM64_16K_PAGES ARCH_APPLE ARM64_CTXR_EXECMEM RUST DRM_ASAHI DRM_APPLE NVME_APPLE MODULE_SIG; do
      if ! has "${config}"; then
        echo "Missing ${config}" 1>&2
        missing_configs=1
      fi
    done
    ! has MODULE_COMPRESS || { echo "MODULE_COMPRESS must be off" 1>&2; missing_configs=1; }
    [ "$(scripts/config -s CRYPTO_ECDSA)" = y ] || { echo "CRYPTO_ECDSA must be built-in (=y)" 1>&2; missing_configs=1; }
    [ "$(scripts/config -s CRYPTO_ECC)" = y ] || { echo "CRYPTO_ECC must be built-in (=y)" 1>&2; missing_configs=1; }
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
    make -j1 INSTALL_DTBS_PATH="%{install-root}%{indep-libdir}/modules/${release}/dtbs" dtbs_install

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
