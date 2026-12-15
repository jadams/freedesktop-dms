kind: stack

depends:
- gnome-build-meta.bst:core-deps/boltd.bst
- gnome-build-meta.bst:core-deps/phodav.bst
- gnome-build-meta.bst:core-deps/systemd-hwdb.bst
- gnome-build-meta.bst:core-deps/xdg-desktop-portal-gnome.bst
- gnome-build-meta.bst:core-deps/xdg-desktop-portal-gtk.bst
- gnome-build-meta.bst:core/meta-gnome-core-os-services.bst
- fdms/desktop.bst
- gnome-build-meta.bst:core/systemd-presets.bst
- gnome-build-meta.bst:gnomeos-deps/NetworkManager-openconnect.bst
- gnome-build-meta.bst:gnomeos-deps/NetworkManager-openvpn.bst
- gnome-build-meta.bst:gnomeos-deps/NetworkManager-vpnc.bst
- gnome-build-meta.bst:gnomeos-deps/alsa-ucm-conf.bst
- gnome-build-meta.bst:gnomeos-deps/bindfs.bst
# libfuse 2 for AppImages (fuse3 alone does not run them)
- fdms/fuse2.bst
- gnome-build-meta.bst:gnomeos-deps/debuginfod-config.bst
- gnome-build-meta.bst:gnomeos-deps/disable-iscsi.bst
- gnome-build-meta.bst:gnomeos-deps/firewalld.bst
- gnome-build-meta.bst:gnomeos-deps/flathub-config.bst
- gnome-build-meta.bst:gnomeos-deps/fprintd.bst
- gnome-build-meta.bst:gnomeos-deps/hidraw-udev.bst
- gnome-build-meta.bst:gnomeos-deps/iio-sensor-proxy.bst
- gnome-build-meta.bst:gnomeos-deps/journald-config.bst
- gnome-build-meta.bst:gnomeos-deps/kmscon.bst
- gnome-build-meta.bst:gnomeos-deps/ld-config.bst
- gnome-build-meta.bst:gnomeos-deps/modprobe-config.bst
- gnome-build-meta.bst:gnomeos-deps/nano-default-editor.bst
- gnome-build-meta.bst:gnomeos-deps/nm-connectivity-config.bst
- gnome-build-meta.bst:gnomeos-deps/noise-suppression-for-voice.bst
- gnome-build-meta.bst:gnomeos-deps/noto-cjk.bst
- gnome-build-meta.bst:gnomeos-deps/ntsync.bst
- gnome-build-meta.bst:gnomeos-deps/oo7-cli.bst
- gnome-build-meta.bst:gnomeos-deps/pam-pkcs11.bst
- gnome-build-meta.bst:gnomeos-deps/pcrlock-config.bst
- gnome-build-meta.bst:gnomeos-deps/plymouth-gnome-theme.bst
- gnome-build-meta.bst:gnomeos-deps/preset-all.bst
- gnome-build-meta.bst:gnomeos-deps/switcheroo-control.bst
- gnome-build-meta.bst:gnomeos-deps/sysext-utils.bst
- gnome-build-meta.bst:gnomeos-deps/sysupdate-config.bst
- gnome-build-meta.bst:gnomeos-deps/udev-hide-usr.bst
- gnome-build-meta.bst:gnomeos-deps/uinput.bst
- gnome-build-meta.bst:gnomeos-deps/uresourced.bst
- gnome-build-meta.bst:gnomeos-deps/vte-config.bst
- gnome-build-meta.bst:gnomeos-deps/wpa-supplicant-config.bst
- gnome-build-meta.bst:gnomeos-deps/wsdd.bst
- gnome-build-meta.bst:gnomeos-deps/zswap-generator.bst
# freedesktop-dms: instead of gnome-build-meta.bst:sdk-platform.bst (GNOME's whole Flatpak
# platform: Yelp, gjs/mozjs, WebKitGTK, ...). The freedesktop-sdk platform
# keeps all codecs and GStreamer plugin packs; the GNOME libraries the
# desktop needs come in as dependencies.
- freedesktop-sdk.bst:platform.bst
- gnome-build-meta.bst:sdk/adwaita-fonts.bst
- gnome-build-meta.bst:sdk/cantarell-fonts.bst
- gnome-build-meta.bst:sdk/gst-plugin-gtk4.bst
- gnome-build-meta.bst:sdk/pinentry.bst
# Pulled in by gnome-software on GNOME OS, which freedesktop-dms drops
- gnome-build-meta.bst:core-deps/fwupd.bst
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
      - gnome-build-meta.bst:gnomeos-deps/deps-x86_64.bst
- arch == "aarch64":
    depends:
      (>):
      - gnome-build-meta.bst:gnomeos-deps/deps-aarch64.bst
- channel == "nightly":
    depends:
      (>):
      - gnome-build-meta.bst:gnomeos-deps/flathub-beta-config.bst
