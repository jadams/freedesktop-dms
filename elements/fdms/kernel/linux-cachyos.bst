# CachyOS kernel (linux-cachyos) built from source.
#
# Overrides freedesktop-sdk.bst:components/linux.bst (see elements/freedesktop-sdk.bst)
# and follows that element's layout, so the rest of the GNOME OS pipeline
# (module signing with our key in gnome-build-meta.bst:gnomeos/initramfs/signed-modules.bst, the
# UKI, kernel-devel, nvidia kernel-open) works unchanged.
#
# Configuration, in order:
#  1. config-cachyos: CachyOS's config
#     (linux-cachyos repo, linux-cachyos/config at d16eb41f38a4)
#  2. cachyos-config.sh: the PKGBUILD's prepare() options (ThinLTO,
#     x86-64-v3, 1000 Hz, ...)
#  3. fdsdk-config.sh: what freedesktop-sdk / GNOME OS require (copied from
#     the freedesktop-sdk junction, MIT), incl. module signing via
#     /keys/linux-module-cert.crt
#  4. fdms-config.sh: freedesktop-dms tweaks
#
# Built with Clang/LLVM like CachyOS; out-of-tree modules (nvidia kernel-open)
# must be built with LLVM=1 too.
kind: make

sources:
- kind: tar
  url: github_files:CachyOS/linux/releases/download/cachyos-7.3.8-1/cachyos-7.3.8-1.tar.gz
  ref: 4e144ec0e94322a50a2fb8d68febef8dd3c940eee5ee2250e2e4f83bcfcf138d
- kind: local
  path: files/fdms/kernel/config-cachyos
- kind: local
  path: files/fdms/kernel/cachyos-config.sh
- kind: local
  path: files/fdms/kernel/config-utils.sh
- kind: local
  path: files/fdms/kernel/fdsdk-config.sh
- kind: local
  path: files/fdms/kernel/fdms-config.sh

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:components/bison.bst
- freedesktop-sdk.bst:components/cpio.bst
- freedesktop-sdk.bst:components/flex.bst
- freedesktop-sdk.bst:components/bc.bst
- freedesktop-sdk.bst:components/gzip.bst
- freedesktop-sdk.bst:components/llvm.bst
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
    # Same localversion files as the PKGBUILD: 7.3.8-1-cachyos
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

    missing_configs=0
    for config in $(cat expected-configs) CACHY LTO_CLANG_THIN CC_IS_CLANG HZ_1000 MODULE_SIG; do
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
