# Contents of the optional coolercontrol system extension
# (gnome-build-meta.bst:gnomeos/coolercontrol/, patches/gnome-build-meta/0008-*).
# Enable it on an installed system with: updatectl enable coolercontrol --now
kind: stack

depends:
- fdms/sysext/coolercontrold.bst
