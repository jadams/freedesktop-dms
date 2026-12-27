kind: script

(@):
- include/sysext-layer.yml

variables:
  sysext-name: sunshine

build-depends:
  (>):
  - fdms/sysext/sunshine/initial-scripts.bst
  - filename: fdms/sysext/sunshine/filesystem.bst
    config:
      location: '/sysroot-sunshine'
