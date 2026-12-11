kind: stack

depends:
- core-deps/boltd.bst
- core-deps/phodav.bst
- core-deps/systemd-hwdb.bst
- core-deps/xdg-desktop-portal-gnome.bst
- core-deps/xdg-desktop-portal-gtk.bst
- core/meta-gnome-core-os-services.bst
- fdms/desktop.bst
- core/systemd-presets.bst
- gnomeos-deps/NetworkManager-openconnect.bst
- gnomeos-deps/NetworkManager-openvpn.bst
- gnomeos-deps/alsa-ucm-conf.bst
- gnomeos-deps/bindfs.bst
- gnomeos-deps/debuginfod-config.bst
- gnomeos-deps/disable-iscsi.bst
- gnomeos-deps/firewalld.bst
- gnomeos-deps/flathub-config.bst
- gnomeos-deps/fprintd.bst
- gnomeos-deps/hidraw-udev.bst
- gnomeos-deps/iio-sensor-proxy.bst
- gnomeos-deps/journald-config.bst
- gnomeos-deps/kmscon.bst
- gnomeos-deps/ld-config.bst
- gnomeos-deps/modprobe-config.bst
- gnomeos-deps/nano-default-editor.bst
- gnomeos-deps/nm-connectivity-config.bst
- gnomeos-deps/noise-suppression-for-voice.bst
- gnomeos-deps/noto-cjk.bst
- gnomeos-deps/ntsync.bst
- gnomeos-deps/oo7-cli.bst
- gnomeos-deps/pam-pkcs11.bst
- gnomeos-deps/pcrlock-config.bst
- gnomeos-deps/plymouth-gnome-theme.bst
- gnomeos-deps/preset-all.bst
- gnomeos-deps/switcheroo-control.bst
- gnomeos-deps/sysext-utils.bst
- gnomeos-deps/sysupdate-config.bst
- gnomeos-deps/udev-hide-usr.bst
- gnomeos-deps/uinput.bst
- gnomeos-deps/uresourced.bst
- gnomeos-deps/vte-config.bst
- gnomeos-deps/wpa-supplicant-config.bst
- gnomeos-deps/wsdd.bst
- gnomeos-deps/zswap-generator.bst
# freedesktop-dms: instead of sdk-platform.bst (GNOME's whole Flatpak
# platform: Yelp, gjs/mozjs, WebKitGTK, ...). The freedesktop-sdk platform
# keeps all codecs and GStreamer plugin packs; the GNOME libraries the
# desktop needs come in as dependencies.
- freedesktop-sdk.bst:platform.bst
- sdk/adwaita-fonts.bst
- sdk/cantarell-fonts.bst
- sdk/gst-plugin-gtk4.bst
- sdk/pinentry.bst
# Pulled in by gnome-software on GNOME OS, which freedesktop-dms drops
- core-deps/fwupd.bst
- freedesktop-sdk.bst:components/tpm2-tss.bst
- freedesktop-sdk.bst:components/desktop-file-utils.bst
- freedesktop-sdk-extra.bst:components/android-udev-rules.bst
- freedesktop-sdk-extra.bst:components/distrobox.bst
- freedesktop-sdk-extra.bst:components/dnsmasq.bst
- freedesktop-sdk-extra.bst:components/mokutil.bst
- freedesktop-sdk-extra.bst:components/nss-mdns.bst
- freedesktop-sdk-extra.bst:components/nvme-cli.bst
- freedesktop-sdk-extra.bst:components/opensc.bst
- freedesktop-sdk-extra.bst:components/spice-vdagent.bst
- freedesktop-sdk-extra.bst:components/toolbox.bst
- freedesktop-sdk-extra.bst:components/zram-generator.bst
- freedesktop-sdk.bst:components/bash-completion.bst
- freedesktop-sdk.bst:components/bash-config.bst
- freedesktop-sdk.bst:components/btrfs-progs.bst
- freedesktop-sdk.bst:components/ccid.bst
- freedesktop-sdk.bst:components/dosfstools.bst
- freedesktop-sdk.bst:components/e2fsprogs.bst
- freedesktop-sdk.bst:components/exfat-progs.bst
- freedesktop-sdk.bst:components/f2fs-tools.bst
- freedesktop-sdk.bst:components/git-lfs.bst
- freedesktop-sdk.bst:components/git.bst
- freedesktop-sdk.bst:components/iproute2.bst
- freedesktop-sdk.bst:components/iputils.bst
- freedesktop-sdk.bst:components/jq.bst
- freedesktop-sdk.bst:components/less.bst
- freedesktop-sdk.bst:components/linux-firmware.bst
- freedesktop-sdk.bst:components/man-db.bst
- freedesktop-sdk.bst:components/nano.bst
- freedesktop-sdk.bst:components/nftables.bst
- freedesktop-sdk.bst:components/open-iscsi.bst
- freedesktop-sdk.bst:components/openssh-systemd.bst
- freedesktop-sdk.bst:components/parted.bst
- freedesktop-sdk.bst:components/pipewire-daemon.bst
- freedesktop-sdk.bst:components/podman.bst
- freedesktop-sdk.bst:components/rsync.bst
- freedesktop-sdk.bst:components/skopeo.bst
- freedesktop-sdk.bst:components/sof-firmware.bst
- freedesktop-sdk.bst:components/steam-devices.bst
- freedesktop-sdk.bst:components/usbutils.bst
- freedesktop-sdk.bst:components/vim.bst
- freedesktop-sdk.bst:components/wireless-regdb-bin.bst
- freedesktop-sdk.bst:components/wireplumber.bst
- freedesktop-sdk.bst:components/xdg-desktop-portal.bst
- freedesktop-sdk.bst:vm/config/sudo.bst
- freedesktop-sdk.bst:vm/mesa-default.bst

(?):
- arch == "x86_64":
    depends:
      (>):
      - gnomeos-deps/deps-x86_64.bst
- arch == "aarch64":
    depends:
      (>):
      - gnomeos-deps/deps-aarch64.bst
- channel == "nightly":
    depends:
      (>):
      - gnomeos-deps/flathub-beta-config.bst
