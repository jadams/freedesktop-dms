# Replaces freedesktop-sdk.bst:extensions/mesa/mesa-extra.bst on aarch64
kind: meson

(@):
- include/aurora-mesa.yml

variables:
  stripdir-suffix: fdms/asahi/mesa.bst # deduplicates with it, as in freedesktop-sdk
  video_codecs: all
