# Apple Silicon early-boot stack (m1n1 stage 2, U-Boot, update-m1n1,
# non-downgrading boot.bin refresh service, and hardware udev/systemd rules).
kind: stack

depends:
- fdms/asahi/m1n1.bst
- fdms/asahi/u-boot.bst
- fdms/asahi/asahi-scripts.bst
