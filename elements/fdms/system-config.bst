# freedesktop-dms: system-wide defaults (udev rules, ...).
kind: manual

sources:
- kind: local
  path: files/fdms/system

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - install -Dm0644 60-fdms-ioscheduler.rules -t "%{install-root}%{indep-libdir}/udev/rules.d"
