# freedesktop-dms's own packages in the image's package set. Overrides
# gnome-build-meta's core/meta-gnome-core-shell.bst (see
# elements/gnome-build-meta.bst), so gnomeos-deps/deps.bst stays unpatched.
kind: stack

depends:
- fdms/desktop.bst
# libfuse 2 for AppImages (fuse3 alone does not run them)
- fdms/fuse2.bst
# What GNOME Shell and the GNOME apps pull in that the system still needs
# (firmware updates, TPM, file system and partitioning tools)
- gnome-build-meta.bst:core-deps/fwupd.bst
- freedesktop-sdk.bst:components/tpm2-tss.bst
- freedesktop-sdk.bst:components/desktop-file-utils.bst
- freedesktop-sdk.bst:components/dosfstools.bst
- freedesktop-sdk.bst:components/e2fsprogs.bst
- freedesktop-sdk.bst:components/exfat-progs.bst
- freedesktop-sdk.bst:components/f2fs-tools.bst
- freedesktop-sdk.bst:components/parted.bst
