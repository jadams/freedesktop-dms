#!/bin/bash
# freedesktop-dms: the configuration steps of CachyOS's linux-cachyos PKGBUILD
# (prepare()), with the build options fixed to:
#
#   _cachy_config=yes  _cpusched=cachyos  _processor_opt=generic_v3
#   _use_llvm_lto=thin _HZ_ticks=1000     _tickrate=full
#   _preempt=full      _hugepage=always   _cc_harder=yes
#   _per_gov=no        _tcp_bbr3=no       _use_kcfi=no
#
# Source: https://github.com/CachyOS/linux-cachyos/blob/master/linux-cachyos/PKGBUILD
# Keep in sync when bumping config-cachyos.
set -eu

# _processor_opt=generic_v3 (x86-64-v3, like CachyOS's v3 repository)
scripts/config -e GENERIC_CPU -d MZEN4 -d X86_NATIVE_CPU --set-val X86_64_VERSION 3

# _cachy_config=yes
scripts/config -e CACHY

# _cpusched=cachyos: EEVDF with the CachyOS tweaks. The PKGBUILD runs
# `scripts/config -e SCHED_BORE` here too, but only the bore flavours apply
# the BORE patch, so it is a no-op for linux-cachyos.

# _use_llvm_lto=thin
scripts/config -d LTO_NONE -e LTO_CLANG_THIN

# QR code panic screen
scripts/config --set-str DRM_PANIC_SCREEN qr_code -e DRM_PANIC_SCREEN_QR_CODE \
    --set-str DRM_PANIC_SCREEN_QR_CODE_URL https://panic.archlinux.org/panic_report# \
    --set-val DRM_PANIC_SCREEN_QR_VERSION 40

# _HZ_ticks=1000
scripts/config -d HZ_300 -e HZ_1000 --set-val HZ 1000

# _tickrate=full
scripts/config -d HZ_PERIODIC -d NO_HZ_IDLE -d CONTEXT_TRACKING_FORCE \
    -e NO_HZ_FULL_NODEF -e NO_HZ_FULL -e NO_HZ -e NO_HZ_COMMON -e CONTEXT_TRACKING

# _preempt=full
scripts/config -e PREEMPT -d PREEMPT_LAZY

# _cc_harder=yes
scripts/config -d CC_OPTIMIZE_FOR_PERFORMANCE -e CC_OPTIMIZE_FOR_PERFORMANCE_O3

# _hugepage=always
scripts/config -d TRANSPARENT_HUGEPAGE_MADVISE -e TRANSPARENT_HUGEPAGE_ALWAYS
