# ALSA UCM profiles for the Apple Silicon sound cards (upstream alsa-ucm-conf has none).
kind: import

sources:
- kind: git_repo
  url: github:aurora-silicon/alsa-ucm-conf-asahi.git
  track: main
  ref: aurora-nightly-20261208-27-gf2be3f4cffc2069a9416e00cb4ce574a5e0ec3f6

config:
  source: ucm2
  target: '%{datadir}/alsa/ucm2'
