# freedesktop-dms: the CachyOS EAC kernel only accepts modules signed with its
# own build-time key, so modules are shipped exactly as CachyOS built them.
# (The element name is kept from gnome-build-meta to minimise the diff.)
kind: manual

build-depends:
- filename: freedesktop-sdk.bst:components/linux.bst
  strict: true
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

config:
  install-commands:
  - |
    mkdir -p "%{install-root}/usr/lib"
    cp -a -T /usr/lib/modules "%{install-root}/usr/lib/modules"

  - |
    version="$(ls -1 /usr/lib/modules | head -n1)"
    # headers live in the devel split (gnomeos-deps/kernel-devel.bst)
    rm -rf "%{install-root}/usr/lib/modules/${version}/build"
    test -f "%{install-root}/usr/lib/modules/${version}/vmlinuz"

variables:
  strip-binaries: ''
  compress-debug-sections: ''
