# freedesktop-dms: the niri + DankMaterialShell desktop, replacing
# gnome-build-meta.bst:core/meta-gnome-core-shell.bst and gnome-build-meta.bst:core/meta-gnome-core-apps.bst.
kind: stack

depends:
# compositor + shell
- fdms/desktop/niri.bst
- gnome-build-meta.bst:sdk/xwayland-satellite.bst
# Xwayland itself: xwayland-satellite spawns it. GNOME OS got it through
# mutter, which is no longer in the image.
- freedesktop-sdk.bst:components/xwayland.bst
- zirconium.bst:desktop/quickshell.bst
- zirconium.bst:desktop/dux-shell.bst
- zirconium.bst:desktop/dux-search.bst
- zirconium.bst:desktop/matugen.bst
- zirconium.bst:desktop/iio-niri.bst
- zirconium.bst:desktop/brightnessctl.bst
- zirconium.bst:desktop/ddcutil.bst
- zirconium.bst:desktop/xdg-terminal-exec.bst
- zirconium.bst:desktop/xdg-native-messaging-proxy.bst
- zirconium.bst:desktop/satty.bst
- zirconium.bst:cli/cava.bst

# login
- fdms/session.bst
- fdms/niri-defaults.bst
- zirconium.bst:core/greetd.bst
- zirconium.bst:desktop/dux-greeter.bst
- zirconium.bst:core/pam-u2f.bst

# apps / integration
# Ghostty is the default terminal (see xdg-terminals.list in fdms/session.bst)
- dakota.bst:bluefin/ghostty.bst
- zirconium.bst:desktop/foot.bst
- zirconium.bst:config/default-icons.bst
- zirconium.bst:desktop/fonts/jetbrains-mono.bst
- zirconium.bst:desktop/fonts/jetbrains-mono-nerd-font.bst
- zirconium.bst:desktop/fonts/maple-mono.bst
- gnome-build-meta.bst:core/gvfs-daemon.bst
- gnome-build-meta.bst:core/nautilus.bst
- zirconium.bst:desktop/xdg-terminal-exec-nautilus.bst
- gnome-build-meta.bst:core/gnome-disk-utility.bst
- zirconium.bst:desktop/input-remapper.bst
- zirconium.bst:desktop/cardwire.bst

# system
# tuned also provides power-profiles-daemon's D-Bus API (tuned-ppd) for DMS
- zirconium.bst:core/tuned.bst
- gnome-build-meta.bst:sdk/adwaita-icon-theme.bst
- fdms/desktop/adwaita-cursors.bst
- gnome-build-meta.bst:sdk/glib-networking.bst
- gnome-build-meta.bst:sdk/gsettings-desktop-schemas.bst
