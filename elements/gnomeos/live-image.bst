kind: script

build-depends:
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst
- freedesktop-sdk.bst:components/jq.bst
- freedesktop-sdk.bst:components/systemd.bst
- freedesktop-sdk.bst:components/dosfstools.bst
- freedesktop-sdk.bst:components/mtools.bst
- freedesktop-sdk.bst:components/util-linux.bst
- freedesktop-sdk.bst:components/erofs-utils.bst
- gnomeos/repart-config-iso.bst
# freedesktop-dms: extensions shipped on the ISO (see 30-extensions.conf)
- filename: gnomeos/snapd/image.bst
  config:
    location: '/sysroot/fdms-extensions'
- filename: gnomeos/usr/image.bst
  config:
    location: '/usr-image'
- filename: gnomeos/signed-boot.bst
  config:
    location: '/sysroot'
- filename: gnomeos/signed-boot-common.bst
  config:
    location: '/sysroot'
- filename: gnomeos/os-release.bst
  config:
    location: '/sysroot'

(?):
- arch == "x86_64":
    build-depends:
      (>):
      - filename: gnomeos/nvidia-modules/image.bst
        config:
          location: '/sysroot/fdms-extensions'
      - filename: gnomeos/nvidia-runtime/image.bst
        config:
          location: '/sysroot/fdms-extensions'

variables:
  repart-seed: 9473a621-1617-4679-87e5-031afef28359

config:
  commands:
  - mkdir -p definitions
  - |
    cp /usr/lib/repart.iso.d/*.conf definitions/

  - |
    # freedesktop-dms: the installer copies the apparmor addon (always) and
    # the nvidia addon (NVIDIA GPUs only) from here to the target's extra.d.
    mkdir -p /sysroot/efi/fdms-addons
    for extra in /sysroot/efi/EFI/Linux/gnomeos_*.efi.extra.d/*; do
      case "${extra}" in
        */live.addon.efi)
          # Keep root=live:gnomeos
          ;;
        */apparmor.addon.efi)
          # freedesktop-dms: AppArmor is on in the live session too (snapd)
          cp "${extra}" /sysroot/efi/fdms-addons/
          ;;
        */nvidia.addon.efi)
          # The live session detects NVIDIA itself (gnomeos-generator)
          mv "${extra}" /sysroot/efi/fdms-addons/
          ;;
        *)
          rm -rf "${extra}"
          ;;
      esac
    done
    ls -la /sysroot/fdms-extensions /sysroot/efi/fdms-addons

  - |
    # Let's make a removable media ESP. We need to remove the
    # fallback. See
    # https://github.com/rhboot/shim/blob/main/README.fallback

    # BOOT/BOOTX64.EFI will boot instead
    rm -rf /sysroot/efi/EFI/%{os-id}
    # We build shim only for x86_64 and aarch64
    case "%{arch}" in
      x86_64|aarch64)
        # remove the fallback so we do not register boot entries
        rm /sysroot/efi/EFI/BOOT/fb*.efi
        # remove MOK manager so we do not write MOKs
        rm /sysroot/efi/EFI/BOOT/mm*.efi
      ;;
    esac
    # The iso should never enroll secure boot keys
    rm -rf /sysroot/efi/loader/keys

  - |
    mkdir -p /var/tmp

  - |
    mkdir -p /build

  - |
    mv /usr-image/mini.usr.raw /sysroot/
    mv /usr-image/mini.usr-verity.raw /sysroot/

  - |
    usr_uuid=$(jq -r '.[0].uuid' /usr-image/mini.repart.json)
    usr_verity_uuid=$(jq -r '.[1].uuid' /usr-image/mini.repart.json)
    cat <<EOF >>definitions/21-usr.conf
    UUID=${usr_uuid}
    EOF
    cat <<EOF >>definitions/20-usr-verity.conf
    UUID=${usr_verity_uuid}
    EOF

  - |
    SYSTEMD_LOG_LEVEL=debug \
      systemd-repart \
        --el-torito=yes \
        --el-torito-volume="%{installer-volume-id}" \
        --el-torito-system=LINUX \
        --el-torito-publisher=%{os-name} \
        --sector-size=512 \
        --definitions=definitions \
        --empty=create \
        --dry-run=no \
        --size=auto \
        --discard=no \
        --offline=true \
        --no-pager \
        --seed=%{repart-seed} \
        --root=/sysroot \
        --split=true \
        /build/disk.raw \
        --json=pretty \
        >'/build/disk.repart.json'

  - |
    mv /build/disk.raw "%{install-root}/disk.iso"
