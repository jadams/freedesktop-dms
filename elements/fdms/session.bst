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
  ref: d67686be1670ed1d9c9cce19d47b99f1b24fa414
  directory: zirconium

build-depends:
- freedesktop-sdk.bst:components/sed.bst
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- gnome-build-meta.bst:gnomeos/sysupdate-config.bst

runtime-depends:
- zirconium.bst:core/greetd.bst
# fdms-keyring-prompter
- gnome-build-meta.bst:sdk/gcr.bst
- gnome-build-meta.bst:sdk/gtk.bst
- gnome-build-meta.bst:sdk/pygobject.bst
- dakota.bst:bluefin/gtk4-layer-shell.bst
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
    # live ISO session: its units come from fdms-live-generator
    install -Dm0755 fdms-live-setup -t "%{install-root}%{libexecdir}"
    install -Dm0755 fdms-live-generator -t "%{install-root}%{indep-libdir}/systemd/system-generators"
    install -Dm0644 greetd-live.toml -t "%{install-root}%{datadir}/fdms"
    # live ISO: merge the snapd/NVIDIA extensions from the ISO (see fdms-live-extensions)
    install -Dm0755 fdms-live-extensions -t "%{install-root}%{libexecdir}"
    # let niri fall back to software rendering inside VMs
    install -Dm0755 60-fdms-niri-vm.sh -t "%{install-root}%{indep-libdir}/systemd/user-environment-generators"
    install -Dm0644 greetd-fdms-vm.conf "%{install-root}%{indep-libdir}/systemd/system/greetd.service.d/fdms-vm.conf"
    # greetd drop-ins and presets (instead of patching GDM units/presets in gnome-build-meta)
    install -Dm0644 greetd-kmscon.conf "%{install-root}%{indep-libdir}/systemd/system/greetd.service.d/kmscon.conf"
    install -Dm0644 greetd-nvidia-persistenced.conf "%{install-root}%{indep-libdir}/systemd/system/greetd.service.d/nvidia-persistenced.conf"
    install -Dm0644 70-fdms.preset -t "%{install-root}%{indep-libdir}/systemd/system-preset"
    install -Dm0644 01-fdms.preset -t "%{install-root}%{indep-libdir}/systemd/user-preset"
    # enroll Secure Boot keys in Setup Mode on real hardware too (usr/layer.bst
    # moves /efi into /usr/share/factory/efi for installed systems)
    case "%{arch}" in
      x86_64|aarch64)
        install -Dm0644 loader.conf "%{install-root}/efi/loader/loader.conf"
        ;;
    esac
    # dsearch only for real users, not the greeter
    install -Dm0644 dsearch-fdms.conf "%{install-root}%{indep-libdir}/systemd/user/dsearch.service.d/fdms.conf"
    # the Secret Service (keyring) for niri sessions, unlocked by pam_oo7 at
    # login; upstream only starts it with gnome-session (see the drop-in)
    install -Dm0644 oo7-daemon-fdms.conf "%{install-root}%{indep-libdir}/systemd/user/oo7-daemon.service.d/fdms.conf"
    install -d "%{install-root}%{indep-libdir}/systemd/user/default.target.wants"
    ln -s ../oo7-daemon.service "%{install-root}%{indep-libdir}/systemd/user/default.target.wants/oo7-daemon.service"
    # keep update checks from breaking services that are starting
    install -Dm0644 tmpfiles-fdms.conf "%{install-root}%{indep-libdir}/tmpfiles.d/fdms.conf"
    # the keyring's password prompt, which GNOME Shell provides on GNOME
    install -Dm0755 fdms-keyring-prompter -t "%{install-root}%{libexecdir}"
    install -Dm0644 org.gnome.keyring.SystemPrompter.service -t "%{install-root}%{datadir}/dbus-1/services"
    install -Dm0644 fdms-keyring-prompter.service -t "%{install-root}%{indep-libdir}/systemd/user"
    # default terminal for xdg-terminal-exec (niri's Mod+T, Nautilus, DMS)
    install -Dm0644 xdg-terminals.list -t "%{install-root}%{datadir}/xdg-terminal-exec"
    # Dux Files, not Nautilus, opens folders
    install -Dm0644 mimeapps.list -t "%{install-root}%{datadir}/applications"
    # sysupdate transfers and features for our optional sysexts, reusing the
    # URL configured in gnome-build-meta's sysupdate-config.bst
    sysupdate_url="$(sed -n 's/^Path=//p' "%{indep-libdir}/sysupdate.d/90-gnomeos-kernel.transfer" | head -n1)"
    test -n "${sysupdate_url}"
    for fname in sysupdate/*; do
      sed "s|@sysupdate-url@|${sysupdate_url}|g" "${fname}" \
        | install -Dm0644 /dev/stdin "%{install-root}%{indep-libdir}/sysupdate.d/$(basename "${fname}")"
    done
    # enable AppArmor sysupdate feature by default without patching upstream apparmor.feature
    install -Dm0644 apparmor-fdms.conf "%{install-root}%{indep-libdir}/sysupdate.d/apparmor.feature.d/50-fdms.conf"
    # ISO partition symlinks for live extensions and installer usr copy
    install -Dm0644 91-fdms-iso.rules -t "%{install-root}%{indep-libdir}/udev/rules.d"
