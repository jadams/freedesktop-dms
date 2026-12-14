# freedesktop-dms: default niri + DankMaterialShell configuration from
# zirconium's dotfiles (github.com/zirconium-dev/zdots, Apache-2.0). Our
# changes are in patches/zdots/. chezmoi is replaced by a one-shot user unit
# that copies the per-user part into $HOME (files/fdms/niri-defaults).
# Ghostty's config is DMS's own default (dms setup would write the same), from
# the DMS repository.
kind: manual

sources:
- kind: git_repo
  url: github:zirconium-dev/zdots.git
  track: main
  ref: f88c84d0c4680576a4a86df3a4d705e620ea4c27
- kind: patch_queue
  path: patches/zdots
- kind: local
  path: files/fdms/niri-defaults
  directory: fdms
- kind: git_repo
  url: github:duxlabs-dev/dux-shell.git
  track: v*.*.*
  ref: v2.1.2-0-g43255a46ea01e9d0de1fe8ce9897c0d71566b2a8
  directory: dms

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/sed.bst

runtime-depends:
- fdms/desktop/niri.bst
- zirconium.bst:desktop/dux-shell.bst

variables:
  strip-binaries: ''

config:
  install-commands:
  - |
    # System-wide niri config, included by every user's config.kdl
    install -dm0755 "%{install-root}%{datadir}/fdms/niri"
    cp -r system/niri/includes "%{install-root}%{datadir}/fdms/niri/"
    install -m0644 system/niri/zirconium.kdl "%{install-root}%{datadir}/fdms/niri/fdms.kdl"

  - |
    # Per-user defaults: chezmoi's source state, with its file name
    # attributes (dot_, private_, .tmpl) resolved
    dest="%{install-root}%{datadir}/fdms/user-defaults"
    for top in dot_config dot_cache private_dot_local; do
      find "${top}" -type f ! -name 'symlink_*' | while read -r f; do
        t="$(printf '%s\n' "${f}" | sed -E 's#(^|/)private_#\1#g; s#(^|/)dot_#\1.#g; s#\.tmpl$##')"
        install -Dm0644 "${f}" "${dest}/${t}"
      done
    done
    # Ghostty is our default terminal (not part of zdots): DMS's default
    # config and matugen theme
    install -Dm0644 dms/core/internal/config/embedded/ghostty.conf "${dest}/.config/ghostty/config"
    install -Dm0644 dms/core/internal/config/embedded/ghostty-colors.conf "${dest}/.config/ghostty/themes/dankcolors"

  - |
    install -Dm0644 LICENSE "%{install-root}%{datadir}/licenses/fdms-niri-defaults/LICENSE"
    install -Dm0755 fdms/fdms-user-defaults -t "%{install-root}%{libexecdir}"
    install -Dm0644 fdms/fdms-user-defaults.service -t "%{install-root}%{indep-libdir}/systemd/user"
    mkdir -p "%{install-root}%{indep-libdir}/systemd/user/graphical-session-pre.target.wants"
    ln -s ../fdms-user-defaults.service "%{install-root}%{indep-libdir}/systemd/user/graphical-session-pre.target.wants/fdms-user-defaults.service"
