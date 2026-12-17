# freedesktop-dms: default niri + DankMaterialShell configuration from
# zirconium's dotfiles (github.com/zirconium-dev/zdots, Apache-2.0). Our
# changes are in patches/zdots/. Instead of chezmoi, the per-user part is
# /etc/skel, which useradd copies into new homes (the installer's account and
# the live user). Ghostty's config is DMS's own default (dms setup would write
# the same), from the DMS repository.
kind: manual

sources:
- kind: git_repo
  url: github:zirconium-dev/zdots.git
  track: main
  ref: f88c84d0c4680576a4a86df3a4d705e620ea4c27
- kind: patch_queue
  path: patches/zdots
- kind: git_repo
  url: github:duxlabs-dev/dux-shell.git
  track: v*.*.*
  ref: v2.1.2-0-g43255a46ea01e9d0de1fe8ce9897c0d71566b2a8
  directory: dms

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/sed.bst
- freedesktop-sdk.bst:components/git.bst
- freedesktop-sdk.bst:components/grep.bst

runtime-depends:
- zirconium.bst:desktop/niri.bst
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
    dest="%{install-root}%{sysconfdir}/skel"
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
    # DMS shows a "What's New" dialog once per release line unless
    # ~/.config/dms/.changelog-<major.minor> exists; new users start on the
    # installed release (taken from the DMS source above, which follows DMS's
    # releases like the DMS zirconium builds)
    line="$(git -C dms describe --tags --abbrev=0 | sed -E 's/^v//; s/^([0-9]+\.[0-9]+).*/\1/')"
    echo "${line}" | grep -Eq '^[0-9]+\.[0-9]+$'
    echo "${line}" | install -Dm0644 /dev/stdin "${dest}/.config/dms/.changelog-${line}"

  - |
    install -Dm0644 LICENSE "%{install-root}%{datadir}/licenses/fdms-niri-defaults/LICENSE"
