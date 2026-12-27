# Replaces gnome-build-meta's sdk-platform.bst (GNOME's whole Flatpak platform:
# Yelp, gjs/mozjs, WebKitGTK, ...) via junction override. Keeps freedesktop-sdk's
# platform (all codecs and GStreamer plugin packs) plus the fonts,
# gst-plugin-gtk4 and pinentry that GNOME's platform pulled in.
kind: stack

depends:
- freedesktop-sdk.bst:platform.bst
- gnome-build-meta.bst:sdk/adwaita-fonts.bst
- gnome-build-meta.bst:sdk/cantarell-fonts.bst
- gnome-build-meta.bst:sdk/gst-plugin-gtk4.bst
- gnome-build-meta.bst:sdk/pinentry.bst
