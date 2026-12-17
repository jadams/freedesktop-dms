# freedesktop-dms's own packages in the image's package set: gnome-build-meta's
# gnomeos-deps/deps.bst, changed by patches/gnome-build-meta/0014-*, depends
# on gnomeos-deps/fdms.bst, which gnome-build-meta.bst overrides with this.
kind: stack

depends:
- fdms/desktop.bst
# libfuse 2 for AppImages (fuse3 alone does not run them)
- fdms/fuse2.bst
