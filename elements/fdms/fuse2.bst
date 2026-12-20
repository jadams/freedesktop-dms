# libfuse 2 (libfuse.so.2), for AppImages built with the old type 2 runtime,
# which loads it at start-up ("dlopen(): error loading libfuse.so.2").
# Neither freedesktop-sdk nor gnome-build-meta ships it; they only have fuse3.
# Only the library: mounting goes through fuse3's setuid fusermount3 (fuse3
# links fusermount to it), which serves libfuse 2 too, as on Debian/Ubuntu.
# 2.9.9 is the last libfuse 2 release, so there is nothing to track.
kind: autotools

sources:
- kind: tar
  url: github_files:libfuse/libfuse/releases/download/fuse-2.9.9/fuse-2.9.9.tar.gz
  ref: d0e69d5d608cc22ff4843791ad097f554dd32540ddc9bed7638cc6fea7c1b4b5
- kind: patch_queue
  path: patches/fuse2

build-depends:
- (@): gnome-build-meta.bst:include/gcc-for-recc.yml
- gnome-build-meta.bst:buildsystems/autotools.bst

depends:
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst

runtime-depends:
- freedesktop-sdk.bst:components/fuse3.bst

variables:
  # util/ is fusermount, mount.fuse and ulockmgr_server, which would clash
  # with fuse3's
  conf-local: >-
    --disable-util
    --disable-example

config:
  install-commands:
    (>):
    # libulockmgr needs ulockmgr_server (util/), and the man pages are for util/
    - |
      rm -f "%{install-root}%{libdir}"/libulockmgr.*
      rm -f "%{install-root}%{includedir}/ulockmgr.h"
      rm -rf "%{install-root}%{mandir}"

