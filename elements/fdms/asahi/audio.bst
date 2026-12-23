# Full Apple Silicon audio enablement & speaker protection stack.
# Paired with the LV2-enabled pipewire-daemon override in elements/gnome-build-meta.bst.
kind: stack

depends:
- fdms/asahi/aurora-audio.bst
- fdms/asahi/speakerguardd.bst
- fdms/asahi/bankstown.bst
- fdms/asahi/triforce.bst
- fdms/asahi/lsp-plugins.bst
- fdms/asahi/lilv.bst
