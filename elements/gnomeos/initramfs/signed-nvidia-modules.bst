# freedesktop-dms: prebuilt (CachyOS-signed) nvidia-open modules plus the
# firmware and modprobe configuration from the userspace driver.
kind: manual

build-depends:
- filename: fdms/kernel/linux-cachyos-eac-nvidia-open.bst
  strict: true
- filename: gnomeos-deps/nvidia-drivers-modules.bst
  strict: true
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

variables:
  strip-binaries: ''
  compress-debug-sections: ''

config:
  install-commands:
  - |
    mkdir -p "%{install-root}/usr/lib"
    cp -a -T /usr/lib/modules "%{install-root}/usr/lib/modules"

  - |
    install -Dm644 -t '%{install-root}%{indep-libdir}/modprobe.d' '%{indep-libdir}/modprobe.d/nvidia.conf'
    install -Dm644 -t '%{install-root}%{indep-libdir}/modules-load.d' '%{indep-libdir}/modules-load.d/nvidia.conf'

  - |
    cp -rT /usr/lib/firmware '%{install-root}%{indep-libdir}/firmware'
