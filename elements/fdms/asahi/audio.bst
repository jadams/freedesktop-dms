# Full Apple Silicon audio enablement & speaker protection stack.
# Paired with the LV2-enabled pipewire-daemon override in elements/gnome-build-meta.bst.
kind: stack

depends:
- fdms/asahi/asahi-audio.bst
- fdms/asahi/speakersafetyd.bst
- fdms/asahi/bankstown.bst
- fdms/asahi/triforce.bst
- fdms/asahi/lsp-plugins.bst
- fdms/asahi/lilv.bst
