# Replaces freedesktop-sdk.bst:extensions/mesa/mesa.bst on aarch64
kind: meson

(@):
- include/aurora-mesa.yml

variables:
  video_codecs: all_free
