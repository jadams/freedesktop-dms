# freedesktop-dms: the niri + DankMaterialShell desktop, replacing
# gnome-build-meta.bst:core/meta-gnome-core-shell.bst and gnome-build-meta.bst:core/meta-gnome-core-apps.bst.
kind: stack

depends:
# compositor + shell
- zirconium.bst:desktop/niri.bst
- gnome-build-meta.bst:sdk/xwayland-satellite.bst
# Xwayland itself: xwayland-satellite spawns it. GNOME OS got it through
# mutter, which is no longer in the image.
- freedesktop-sdk.bst:components/xwayland.bst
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
# delta downloads for system updates
- fdms/delta.bst
# tuned also provides power-profiles-daemon's D-Bus API (tuned-ppd) for DMS
- zirconium.bst:core/tuned.bst
# GameMode's daemon: games and Flatpak launchers (Steam, Lutris, Heroic) ask
# for it, through the GameMode portal from inside Flatpak
- freedesktop-sdk.bst:components/gamemode-daemon.bst
- gnome-build-meta.bst:sdk/adwaita-icon-theme.bst
- gnome-build-meta.bst:sdk/glib-networking.bst
- gnome-build-meta.bst:sdk/gsettings-desktop-schemas.bst

(?):
# sched_ext schedulers (scx_lavd, scx_bpfland, ...) for the CachyOS kernel's
# sched_ext, and scx_loader to switch them (scxctl). None runs until started;
# set default_sched in /etc/scx_loader.toml to start one at boot.
# x86_64 only: scx-scheds links tikv-jemalloc-sys (compiled for 4K pages),
# which aborts on Apple Silicon's 16K-page kernel.
- arch == "x86_64":
    depends:
      (>):
      - zirconium.bst:gamerslop/scx-scheds.bst
      - zirconium.bst:gamerslop/scx-tools.bst
# Apple Silicon audio DSP + speaker protection, early-boot stack updates
# (aura, U-Boot, update-m1n1, hardware presets), and vendor firmware tools.
- arch == "aarch64":
    depends:
      (>):
      - fdms/asahi/audio.bst
      - fdms/asahi/boot.bst
      - fdms/asahi/asahi-firmware.bst
