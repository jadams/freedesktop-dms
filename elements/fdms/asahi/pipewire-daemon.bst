# LV2-enabled PipeWire daemon override for aarch64.
# Replaces only freedesktop-sdk.bst:components/pipewire-daemon.bst so
# components/pipewire.bst (client library) and its consumers stay cached.
kind: filter

build-depends:
- fdms/asahi/pipewire-base.bst

runtime-depends:
- freedesktop-sdk.bst:components/avahi-libs.bst
- freedesktop-sdk.bst:components/avahi.bst
- freedesktop-sdk.bst:components/bluez-libs.bst
- freedesktop-sdk.bst:components/bluez.bst
- freedesktop-sdk.bst:components/fftw.bst
- freedesktop-sdk.bst:components/libcamera.bst
- freedesktop-sdk.bst:components/libebur128.bst
- freedesktop-sdk.bst:components/liblc3.bst
- freedesktop-sdk.bst:components/libldac.bst
- freedesktop-sdk.bst:components/libmysofa.bst
- freedesktop-sdk.bst:components/libpulse.bst
- freedesktop-sdk.bst:components/pipewire.bst
- freedesktop-sdk.bst:components/rtkit.bst
- freedesktop-sdk.bst:components/sbc.bst
- freedesktop-sdk.bst:components/webrtc-audio-processing.bst
- freedesktop-sdk.bst:components/wireplumber.bst
- fdms/asahi/lilv.bst

config:
  include:
  - daemon
  include-orphans: False
