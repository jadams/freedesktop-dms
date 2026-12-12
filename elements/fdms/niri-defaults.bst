# freedesktop-dms: default niri + DankMaterialShell configuration.
# Adapted from github.com/zirconium-dev/zdots (Apache-2.0) at
# f88c84d0c4680576a4a86df3a4d705e620ea4c27; chezmoi is replaced by a
# one-shot user unit that copies the per-user part into $HOME.
kind: manual

sources:
- kind: local
  path: files/fdms/niri-defaults

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

runtime-depends:
- fdms/desktop/niri.bst
- fdms/desktop/dux-shell.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    install -dm0755 "%{install-root}%{datadir}/fdms/niri" "%{install-root}%{datadir}/fdms/user-defaults"
    cp -r system/. "%{install-root}%{datadir}/fdms/niri/"
    cp -r user/. "%{install-root}%{datadir}/fdms/user-defaults/"
    install -Dm0644 LICENSE.zdots "%{install-root}%{datadir}/licenses/fdms-niri-defaults/LICENSE"
    install -Dm0755 fdms-user-defaults -t "%{install-root}%{libexecdir}"
    install -Dm0644 fdms-user-defaults.service -t "%{install-root}%{indep-libdir}/systemd/user"
    mkdir -p "%{install-root}%{indep-libdir}/systemd/user/graphical-session-pre.target.wants"
    ln -s ../fdms-user-defaults.service "%{install-root}%{indep-libdir}/systemd/user/graphical-session-pre.target.wants/fdms-user-defaults.service"
