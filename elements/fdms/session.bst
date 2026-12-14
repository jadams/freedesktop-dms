# freedesktop-dms: greetd/dms-greeter session glue, the live session.
# DMS's CLI policy and the greeter's environment come from zirconium's shared
# files (github.com/zirconium-dev/zirconium, mkosi.extra); greetd-spawn and
# xdg-terminals.list started from there too but are ours (files/fdms/session).
kind: manual

sources:
- kind: local
  path: files/fdms/session
- kind: git_repo
  url: github:zirconium-dev/zirconium.git
  track: main
  ref: 8f3117c356542cbaa0569e0e0654fd1b36e05a13
  directory: zirconium

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- zirconium.bst:core/greetd.bst
- zirconium.bst:desktop/dux-greeter.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    install -Dm0644 greetd-spawn -t "%{install-root}%{sysconfdir}/pam.d"
    install -Dm0644 fdms-login.pam "%{install-root}%{sysconfdir}/pam.d/fdms-login"
    install -Dm0644 zirconium/mkosi.extra%{datadir}/greetd/greetd-spawn.pam_env.conf greetd.pam_env.conf -t "%{install-root}%{datadir}/greetd"
    install -Dm0644 zirconium/mkosi.extra%{datadir}/dms/cli-policy.json -t "%{install-root}%{datadir}/dms"
    # live ISO session (see fdms-live-setup.service)
    install -Dm0755 fdms-live-setup -t "%{install-root}%{libexecdir}"
    install -Dm0755 fdms-live-generator -t "%{install-root}%{indep-libdir}/systemd/system-generators"
    install -Dm0644 greetd-live.toml -t "%{install-root}%{datadir}/fdms"
    install -Dm0644 fdms-live-setup.service -t "%{install-root}%{indep-libdir}/systemd/system"
    # live ISO: merge the snapd/NVIDIA extensions from the ISO (see fdms-live-extensions)
    install -Dm0755 fdms-live-extensions -t "%{install-root}%{libexecdir}"
    install -Dm0644 fdms-live-extensions.service -t "%{install-root}%{indep-libdir}/systemd/system"
    mkdir -p "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants"
    ln -s ../fdms-live-extensions.service "%{install-root}%{indep-libdir}/systemd/system/multi-user.target.wants/fdms-live-extensions.service"
    # let niri fall back to software rendering inside VMs
    install -Dm0755 60-fdms-niri-vm.sh -t "%{install-root}%{indep-libdir}/systemd/user-environment-generators"
    # dsearch only for real users, not the greeter
    install -Dm0644 dsearch-fdms.conf "%{install-root}%{indep-libdir}/systemd/user/dsearch.service.d/fdms.conf"
    # default terminal for xdg-terminal-exec (niri's Mod+T, Nautilus, DMS)
    install -Dm0644 xdg-terminals.list -t "%{install-root}%{datadir}/xdg-terminal-exec"
