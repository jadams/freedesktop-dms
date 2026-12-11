kind: script

build-depends:
- freedesktop-sdk.bst:components/jq.bst
- filename: gnomeos/usr/image.bst
  config:
    location: /usr-image
- filename: gnomeos/signed-boot.bst
  config:
    location: /signed-boot
- filename: gnomeos/codecs-extra/image.bst
  config:
    location: "%{install-root}"
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

(?):
- arch == "x86_64":
    build-depends:
      (>):
      - filename: gnomeos/nvidia-modules/initrd.bst
        config:
          location: /nvidia-initrd

config:
  commands:
  - |
    set -x

    usr_part_uuid="$(jq -r '(.[] | select(.file | match("/10-usr.conf$"))).uuid' /usr-image/mini.repart.json)"
    usr_verity_part_uuid=$(jq -r '(.[] | select(.type | match("^usr-.*-verity$"))).uuid' /usr-image/mini.repart.json)

    mv /usr-image/mini.usr-verity.raw "%{install-root}/usr-%{systemd-arch}_%{image-version}_${usr_verity_part_uuid}.verity"
    mv /usr-image/mini.usr.raw "%{install-root}/usr-%{systemd-arch}_%{image-version}_${usr_part_uuid}.raw"

  - |
    set -x

    # freedesktop-dms: Type #1 boot entry pieces (see gnomeos/signed-boot.bst)
    v='%{image-version}'
    a='%{systemd-arch}'
    cp "/signed-boot/efi/fdms/fdms_${v}.vmlinuz" "%{install-root}/fdms-kernel-${a}_${v}.vmlinuz"
    cp "/signed-boot/efi/fdms/fdms_${v}.initrd" "%{install-root}/fdms-initrd-${a}_${v}.img"
    if [ -f "/signed-boot/efi/fdms/fdms_${v}.ucode" ]; then
      cp "/signed-boot/efi/fdms/fdms_${v}.ucode" "%{install-root}/fdms-ucode-${a}_${v}.cpio"
    fi
    cp "/signed-boot/efi/loader/entries/fdms_${v}.conf" "%{install-root}/fdms-entry-${a}_${v}.conf"
    cp "/signed-boot/efi/loader/entries/fdms-safe_${v}.conf" "%{install-root}/fdms-entry-safe-${a}_${v}.conf"
    case '%{arch}' in
      x86_64)
        cp "/signed-boot/efi/fdms-extra/fdms-nvidia_${v}.conf" "%{install-root}/fdms-entry-nvidia-${a}_${v}.conf"
        cp /nvidia-initrd/nvidia-initrd.img "%{install-root}/fdms-nvidia-initrd-${a}_${v}.img"
      ;;
    esac

  - |
    cd "%{install-root}"
    sha256sum * | tee SHA256SUMS
