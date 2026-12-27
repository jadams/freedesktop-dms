kind: manual

(@):
- include/sysext-image.yml

variables:
  sysext-name: coolercontrol
  repart-seed: 9a799e97-5ccf-4648-ac30-e02f2e35df0b

build-depends:
  (>):
  - filename: fdms/sysext/coolercontrol/layer.bst
    config:
      location: '/sysroot'
