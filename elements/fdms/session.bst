# freedesktop-dms: greetd/dms-greeter session glue.
# Files vendored from github.com/zirconium-dev/zirconium (mkosi.extra) at
# 1ac08114cf033bd5442b942db3f247f8a3627250.
kind: manual

sources:
- kind: local
  path: files/fdms/session

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- fdms/core/greetd.bst
- fdms/desktop/dux-greeter.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    install -Dm0644 greetd-spawn -t "%{install-root}%{sysconfdir}/pam.d"
    install -Dm0644 greetd-spawn.pam_env.conf greetd.pam_env.conf -t "%{install-root}%{datadir}/greetd"
    install -Dm0644 cli-policy.json -t "%{install-root}%{datadir}/dms"
    # live ISO session (see fdms-live-setup.service)
    install -Dm0755 fdms-live-setup fdms-greetd -t "%{install-root}%{libexecdir}"
    install -Dm0644 fdms-live-setup.service -t "%{install-root}%{indep-libdir}/systemd/system"
    install -Dm0644 greetd-fdms-live.conf "%{install-root}%{indep-libdir}/systemd/system/greetd.service.d/fdms-live.conf"
    # open the installer in the live session (see fdms-installer.service)
    install -Dm0644 fdms-installer.service -t "%{install-root}%{indep-libdir}/systemd/user"
    mkdir -p "%{install-root}%{indep-libdir}/systemd/user/graphical-session.target.wants"
    ln -s ../fdms-installer.service "%{install-root}%{indep-libdir}/systemd/user/graphical-session.target.wants/fdms-installer.service"
