# freedesktop-dms: fdms-update, what DMS's updater runs (through its
# systemd-sysupdate backend, patches/zirconium/), and fdms-updated, the
# D-Bus-activated system service that does the work as root after asking
# polkit. It rebuilds the next /usr image from the installed ones plus the
# chunks they lack (desync, as a library), points systemd-sysupdate at it
# and installs the update through systemd-sysupdated's D-Bus API; see
# files/fdms/update/.
kind: manual

sources:
- kind: local
  path: files/fdms/update
- kind: go_mod_vendor

  ref:
  - module: github.com/ProtonMail/go-crypto
    version: v1.5.2
    sha256sum: 6ce5df4da97350b69637df5918fa1431816180ca1ab3a9850b3f69c14575a7e8
  - module: github.com/boljen/go-bitmap
    version: v0.0.0-20151001105940-23cd2fb0ce7d
    sha256sum: ee65d6ec255c8b36649f4fe49c35bd99ceffb4478a6f582fe7334ad47a9e9fbf
  - module: github.com/clipperhouse/uax29/v2
    version: v2.7.0
    sha256sum: 67b1278f1ffb4e4d783a390e48fe7396864650138e785d4b4bfca5914333f761
  - module: github.com/cloudflare/circl
    version: v1.6.3
    sha256sum: 9aed6385d52ccd66e0a3b8cc093b5f0e7744640485405dd08c8ef89ef6bbeb06
  - module: github.com/dchest/siphash
    version: v1.2.3
    sha256sum: 291faeb3d0f046d82357675347523408e456d2a53b11036163d08120f8127566
  - module: github.com/fatih/color
    version: v1.19.0
    sha256sum: 694b4265dc678e2a65b196371d5a6ec4eed3739f12a16021dcd2f0c1355d0ec6
  - module: github.com/folbricht/desync
    version: v1.2.1
    sha256sum: a26923d9ab7039176f8f68f7bbc5fddd06d701dc791fce58d44ede796be2787c
  - module: github.com/folbricht/tempfile
    version: v0.0.1
    sha256sum: e14036d326c39268700a6b613ff35fa4a9db1791bbf4c542a91c37b7fc259b26
  - module: github.com/godbus/dbus/v5
    version: v5.2.4
    sha256sum: 2a3a2996c274cbb735aa7f634dbcc0b292c0dff154447896d3a95955d078fb83
  - module: github.com/hanwen/go-fuse/v2
    version: v2.11.0
    sha256sum: 0e68bc0c0c1a570d9c5f7d09a1fdc6fdc9c7030a85638565734bd971c8cf553b
  - module: github.com/klauspost/compress
    version: v1.20.5
    sha256sum: 2cb95c464f1c1522b3299759fe0dca47470451b0563274235f5910e5c8867847
  - module: github.com/kylelemons/godebug
    version: v1.1.0
    sha256sum: dbbd0ce8c2f4932bb03704d73026b21af12bd68d5b8f4798dbf10a487a2b6d13
  - module: github.com/mattn/go-colorable
    version: v0.1.16
    sha256sum: 1b43236db9dc34e69edf02373e3ba86c058cc34c672f3e3610425cadcf6efd57
  - module: github.com/mattn/go-isatty
    version: v0.0.20
    sha256sum: f2d5f89ca451577e17464b9bb596dc0d0ecececb5eaa63622c41b57cd0b7b8cc
  - module: github.com/mattn/go-runewidth
    version: v0.0.24
    sha256sum: d517d2a2c73f75892a25c895ed40313b4906264e76a64509e3c2215800d34210
  - module: github.com/moby/sys/mountinfo
    version: v0.7.2
    sha256sum: 94f79687bc3b72ca4cc60fafda851454fefc0ef04bdb4499e8c7c2b2e231b5d3
  - module: github.com/pkg/xattr
    version: v0.4.12
    sha256sum: 3657614c6f28f6298164935f48af2515835ae04190ed9f6954b5cdf89b1aee21
  - module: github.com/stretchr/testify
    version: v1.12.1
    sha256sum: 6874ed1c4b0b7e9feb27989b16c179b36590020633436ae260cefc5f5565589f
  - module: go.yaml.in/yaml/v3
    version: v3.0.5
    sha256sum: f2d70caa35f66283aec58b889af8c5f07c374c5934be27a738c1215263e19205
  - module: golang.org/x/crypto
    version: v0.60.0
    sha256sum: 9e6c799df7d9d95a47ca1773ba0d141ca6068059c9169bc79c18fe0e5b5e27a1
  - module: golang.org/x/sync
    version: v0.25.0
    sha256sum: c27da17d7e217dec0c2f8c715e5ce2b92815fa76fc08da13c41a73dd6a67dfe0
  - module: golang.org/x/sys
    version: v0.50.0
    sha256sum: b115e8a144a7c9d1df3ffb8af20b283e162844b5b624a97ee342955cca69b9e6
  - module: golang.org/x/term
    version: v0.48.0
    sha256sum: 3f6dfe1b6031005d556ad54027c191636299aa4496fd631d1b1dcd23ada8bec7
  - module: gopkg.in/cheggaaa/pb.v1
    version: v1.0.28
    sha256sum: 39725f9f37aac44dd55bdc9ade65a2d066953a090456298d34203257fc7e8ee9
build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-make.bst
- freedesktop-sdk.bst:components/go.bst

runtime-depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

config:
  build-commands:
  # go_mod_vendor copies go.mod's go line into vendor/modules.txt with its
  # trailing comment (github.com/philhofer/fwd: "go 1.20 // ..."), which go
  # then misreads as the version "go"
  - sed -i 's|^\(## explicit; go [0-9.]*\) //.*|\1|' vendor/modules.txt
  - go build -trimpath -o . ./cmd/fdms-update ./cmd/fdms-updated
  # the delta download's tests (internal/update): a change that breaks them
  # would otherwise only show as clients falling back to full downloads
  - go test ./...
  install-commands:
  - |
    install -Dm0755 fdms-update -t "%{install-root}%{bindir}"
    install -Dm0755 fdms-updated -t "%{install-root}%{libexecdir}"
    install -Dm0644 fdms-updated.service -t "%{install-root}%{indep-libdir}/systemd/system"
    install -Dm0644 org.freedesktop_dms.Update1.service -t "%{install-root}%{datadir}/dbus-1/system-services"
    install -Dm0644 org.freedesktop_dms.Update1.conf -t "%{install-root}%{datadir}/dbus-1/system.d"
    install -Dm0644 org.freedesktop-dms.update.policy -t "%{install-root}%{datadir}/polkit-1/actions"
