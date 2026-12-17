# gnome-build-meta's freedesktop-sdk junction, so that our elements, zirconium
# and dakota all use the one gnome-build-meta builds with (its version,
# options and overrides). Our own overrides of freedesktop-sdk elements are on
# gnome-build-meta.bst.
kind: link

config:
  target: gnome-build-meta.bst:freedesktop-sdk.bst
