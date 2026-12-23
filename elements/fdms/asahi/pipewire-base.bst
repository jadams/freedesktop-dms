# LV2-enabled PipeWire build for Apple Silicon (Aurora audio DSP filter-chain).
# Mirrors freedesktop-sdk.bst:components/_private/pipewire-base.bst with
# -Dlv2=enabled and lilv so libspa-filter-graph-plugin-lv2.so is built.
kind: meson

build-depends:
- freedesktop-sdk.bst:public-stacks/buildsystem-meson.bst
- freedesktop-sdk.bst:bootstrap/grep.bst
- freedesktop-sdk.bst:components/alsa-lib.bst
- freedesktop-sdk.bst:components/avahi-libs.bst
- freedesktop-sdk.bst:components/avahi.bst
- freedesktop-sdk.bst:components/bluez-libs.bst
- freedesktop-sdk.bst:components/bluez.bst
- freedesktop-sdk.bst:components/dbus.bst
- freedesktop-sdk.bst:components/doxygen.bst
- freedesktop-sdk.bst:components/fftw.bst
- freedesktop-sdk.bst:components/gstreamer-plugins-base.bst
- freedesktop-sdk.bst:components/gtk-doc.bst
- freedesktop-sdk.bst:components/libcamera.bst
- freedesktop-sdk.bst:components/libebur128.bst
- freedesktop-sdk.bst:components/liblc3.bst
- freedesktop-sdk.bst:components/libldac.bst
- freedesktop-sdk.bst:components/libmysofa.bst
- freedesktop-sdk.bst:components/libpulse.bst
- freedesktop-sdk.bst:components/libusb.bst
- freedesktop-sdk.bst:components/patchelf.bst
- freedesktop-sdk.bst:components/python3-docutils.bst
- freedesktop-sdk.bst:components/rtkit.bst
- freedesktop-sdk.bst:components/sbc.bst
- freedesktop-sdk.bst:components/systemd-libs.bst
- freedesktop-sdk.bst:components/systemd.bst
- freedesktop-sdk.bst:components/vulkan-headers.bst
- freedesktop-sdk.bst:components/webrtc-audio-processing.bst
- fdms/asahi/lilv.bst

variables:
  meson-local: >-
    -Daudiotestsrc=disabled
    -Djack=disabled
    -Droc=disabled
    -Dvideotestsrc=disabled
    -Dvolume=disabled
    -Dvulkan=disabled
    -Ddocs=disabled
    -Dman=disabled
    -Dbluez5-codec-ldac=enabled
    -Dbluez5-codec-ldac-dec=disabled
    -Dbluez5-codec-aptx=disabled
    -Dbluez5-codec-aac=disabled
    -Dlibcamera=enabled
    -Dpipewire-v4l2=disabled
    -Dlibcanberra=disabled
    -Dbluez5-codec-lc3plus=disabled
    -Dlv2=enabled
    -Dlibjack-path=%{libdir}
    -Djack-devel=true
    -Dudevrulesdir=$(pkg-config --variable=udevdir udev)/rules.d
    -Dsession-managers=[]
    -Dlibffado=disabled
    -Dsdl2=disabled
    -Dsnap=disabled
    -Dfftw=enabled
    -Dbluez5-plc-spandsp=disabled
    -Donnxruntime=disabled

config:
  install-commands:
    (>):
    - |
      for module in '%{install-root}%{libdir}'/pipewire-0.3/*.so; do
        if ! objdump -x "${module}" | grep -q 'NEEDED *libpipewire-module-'; then
          patchelf --remove-rpath "${module}"
        fi
      done

    - |
      mkdir -p "%{install-root}%{sysconfdir}/alsa/conf.d"
      ln -svf "%{datadir}/alsa/alsa.conf.d/50-pipewire.conf" "%{install-root}%{sysconfdir}/alsa/conf.d/50-pipewire.conf"

public:
  bst:
    split-rules:
      daemon:
      - '%{bindir}/pipewire*'
      - '%{libdir}/libjackserver.so*'
      - '%{libdir}/spa-0.2/alsa'
      - '%{libdir}/spa-0.2/alsa/**'
      - '%{libdir}/spa-0.2/bluez5'
      - '%{libdir}/spa-0.2/bluez5/**'
      - '%{libdir}/spa-0.2/v4l2'
      - '%{libdir}/spa-0.2/v4l2/**'
      - '%{libdir}/spa-0.2/libcamera'
      - '%{libdir}/spa-0.2/libcamera/**'
      - '%{libdir}/spa-0.2/filter-graph/**'
      - '%{libdir}/pipewire-0.3/libpipewire-module-access.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-echo-cancel.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-filter-chain.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-link-factory.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-portal.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-profiler.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-protocol-pulse.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-protocol-simple.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-pulse-tunnel.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-raop-discover.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-snapcast-discover.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-spa-device.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-spa-node-factory.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-spa-node.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-rtp-session.so'
      - '%{libdir}/pipewire-0.3/libpipewire-module-zeroconf-discover.so'
      - '%{sysconfdir}/pipewire/media-session.d'
      - '%{sysconfdir}/pipewire/media-session.d/**'
      - '%{sysconfdir}/pipewire/pipewire*'
      - '%{datadir}/alsa/alsa.conf.d/99-pipewire-default.conf'
      - '%{datadir}/alsa-card-profile'
      - '%{datadir}/alsa-card-profile/**'
      - '%{indep-libdir}/systemd'
      - '%{indep-libdir}/systemd/**'
      - '%{indep-libdir}/udev'
      - '%{indep-libdir}/udev/**'
      - '%{debugdir}%{bindir}/pipewire*.debug'
      - '%{debugdir}%{libdir}/libjackserver.so*'
      - '%{debugdir}%{libdir}/spa-0.2/alsa'
      - '%{debugdir}%{libdir}/spa-0.2/alsa/**'
      - '%{debugdir}%{libdir}/spa-0.2/bluez5'
      - '%{debugdir}%{libdir}/spa-0.2/bluez5/**'
      - '%{debugdir}%{libdir}/spa-0.2/v4l2'
      - '%{debugdir}%{libdir}/spa-0.2/v4l2/**'
      - '%{debugdir}%{libdir}/spa-0.2/libcamera'
      - '%{debugdir}%{libdir}/spa-0.2/libcamera/**'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-access.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-echo-cancel.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-filter-chain.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-link-factory.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-portal.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-profiler.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-protocol-pulse.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-protocol-simple.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-pulse-tunnel.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-spa-device.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-spa-node-factory.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-spa-node.so.debug'
      - '%{debugdir}%{libdir}/pipewire-0.3/libpipewire-module-zeroconf-discover.so.debug'

  cpe:
    product: pipewire

sources:
- kind: git_repo
  url: freedesktop:PipeWire/pipewire.git
  track: '1.6.11*'
  ref: 1.6.11-0-g4287f31510771fc999f8a58a024c81ca10b8d55f
- kind: patch
  path: patches/pipewire/0001-spa-libcamera-device-0.8-compatibility.patch
# Aurora Silicon's fixes for the speakerguardd speaker graph (fedora-aurora packages/pipewire).
# Its libpipewire patches (1013, 1014, 1016) are left out: the image takes that
# library from freedesktop-sdk.bst:components/pipewire.bst, not from this build.
- kind: patch
  path: patches/pipewire/aurora/1005-filter-graph-follow-plugin-latency-after-activation.patch
- kind: patch
  path: patches/pipewire/aurora/1006-filter-graph-keep-the-software-volume-at-unity-on-ev.patch
- kind: patch
  path: patches/pipewire/aurora/1007-alsa-back-off-a-refused-snd_pcm_start-and-rate-limit.patch
- kind: patch
  path: patches/pipewire/aurora/1008-alsa-a-start-on-a-suspended-PCM-is-expected-not-an-error.patch
- kind: patch
  path: patches/pipewire/aurora/1010-alsa-prepare-a-stream-again-after-its-start-failed.patch
- kind: patch
  path: patches/pipewire/aurora/1015-filter-graph-let-a-volume-control-carry-the-mute-sof.patch
