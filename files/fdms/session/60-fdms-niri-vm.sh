#!/bin/sh
# freedesktop-dms: systemd user environment generator.
# niri rejects software (llvmpipe) renderers, so in a VM without a
# virgl/passthrough GPU (LXD, plain virtio-vga) the session stays black.
# Let niri use software rendering, but only inside virtual machines; see
# patches/zirconium/0001-niri-allow-software-rendering-in-VMs.patch. A hardware renderer
# is still preferred whenever one exists.
if systemd-detect-virt --vm --quiet; then
    echo NIRI_ALLOW_SOFTWARE_RENDERING=1
fi
