# freedesktop-dms: the niri + DankMaterialShell desktop, replacing
# core/meta-gnome-core-shell.bst and core/meta-gnome-core-apps.bst.
kind: stack

depends:
# compositor + shell
- fdms/desktop/niri.bst
- sdk/xwayland-satellite.bst
# Xwayland itself: xwayland-satellite spawns it. GNOME OS got it through
# mutter, which is no longer in the image.
- freedesktop-sdk.bst:components/xwayland.bst
- fdms/desktop/quickshell.bst
- fdms/desktop/dux-shell.bst
- fdms/desktop/dux-search.bst
- fdms/desktop/matugen.bst
- fdms/desktop/iio-niri.bst
- fdms/desktop/brightnessctl.bst
- fdms/desktop/ddcutil.bst
- fdms/desktop/xdg-terminal-exec.bst
- fdms/desktop/xdg-native-messaging-proxy.bst
- fdms/desktop/satty.bst
- fdms/cli/cava.bst

# login
- fdms/session.bst
- fdms/niri-defaults.bst
- fdms/core/greetd.bst
- fdms/desktop/dux-greeter.bst
- fdms/core/pam-u2f.bst

# apps / integration
# Ghostty is the default terminal (see xdg-terminals.list in fdms/session.bst)
- fdms/desktop/ghostty.bst
- fdms/desktop/foot.bst
- fdms/config/default-icons.bst
- fdms/desktop/fonts/jetbrains-mono.bst
- fdms/desktop/fonts/jetbrains-mono-nerd-font.bst
- fdms/desktop/fonts/maple-mono.bst
- core/gvfs-daemon.bst
- core/nautilus.bst
- fdms/desktop/xdg-terminal-exec-nautilus.bst
- core/gnome-disk-utility.bst
- fdms/desktop/input-remapper.bst
- fdms/desktop/cardwire.bst

# system
# tuned also provides power-profiles-daemon's D-Bus API (tuned-ppd) for DMS
- fdms/core/tuned.bst
- sdk/adwaita-icon-theme.bst
- fdms/desktop/adwaita-cursors.bst
- sdk/glib-networking.bst
- sdk/gsettings-desktop-schemas.bst
