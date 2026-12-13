# Contents of the optional sunshine system extension
# (gnome-build-meta.bst:gnomeos/sunshine/, patches/gnome-build-meta/0009-*).
# Enable it on an installed system with: updatectl enable sunshine --now
# Sunshine is not started automatically because it opens network ports;
# start it per user with: systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service
kind: stack

depends:
- fdms/sysext/sunshine/sunshine.bst
