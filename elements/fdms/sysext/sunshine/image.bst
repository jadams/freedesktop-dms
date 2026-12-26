kind: manual

(@):
- include/sysext-image.yml

variables:
  sysext-name: sunshine
  repart-seed: 5c4f140c-7ccd-4fd1-86e8-1256661520f8

build-depends:
  (>):
  - filename: fdms/sysext/sunshine/layer.bst
    config:
      location: '/sysroot'
