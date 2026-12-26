kind: script

(@):
- include/sysext-layer.yml

variables:
  sysext-name: coolercontrol

build-depends:
  (>):
  - fdms/sysext/coolercontrol/initial-scripts.bst
  - filename: fdms/sysext/coolercontrol/filesystem.bst
    config:
      location: '/sysroot-coolercontrol'
