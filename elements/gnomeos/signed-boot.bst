# freedesktop-dms: Type #1 Boot Loader Specification entries instead of a UKI.
#
# The CachyOS EAC kernel is Authenticode-signed by CachyOS and must be booted
# unmodified (EAC v2 trusts that signature), so it cannot be wrapped into our
# own signed UKI. systemd-boot (signed with our DB key) loads it through the
# firmware/shim verification against the CachyOS EAC CA that efi-keys.bst
# enrolls into db.
#
# Trade-off vs. GNOME OS: the kernel command line (incl. usrhash) and the
# initrd are not signed, and there are no signed PCR policies. TPM unlock is
# bound to PCR 7 instead (see files/secure-repart-config/main/50-root.conf).
#
# Layout produced under /efi:
#   fdms/fdms_<ver>.vmlinuz       CachyOS-signed kernel, untouched
#   fdms/fdms_<ver>.initrd        our initramfs
#   fdms/fdms_<ver>.ucode         CPU microcode (x86_64)
#   loader/entries/fdms_<ver>.conf        default entry
#   loader/entries/fdms-safe_<ver>.conf   safe mode
#   fdms-extra/fdms-live_<ver>.conf       live ISO entry (moved by live-image.bst)
kind: manual

build-depends:
- gnomeos/os-release.bst
- filename: freedesktop-sdk.bst:components/linux.bst
  strict: true
- filename: gnomeos/initramfs/image.bst
  strict: true
- filename: gnomeos/usr/image.bst
  strict: true
  config:
    location: /usr-image
- freedesktop-sdk.bst:components/jq.bst
- freedesktop-sdk.bst:components/sed.bst
- freedesktop-sdk.bst:components/gawk.bst
- freedesktop-sdk.bst:public-stacks/runtime-gnu.bst

(?):
- arch == "x86_64":
    build-depends:
      (>):
      - filename: gnomeos-deps/microcode.bst
        strict: true

variables:
  strip-binaries: ''
  compress-debug-sections: ''
  # lockdown/sig_enforce are forced by the CachyOS EAC kernel config anyway,
  # they are kept here so the intent is explicit.
  #
  # system.hostname credential: the CachyOS kernel has
  # CONFIG_DEFAULT_HOSTNAME="cachyos", and systemd keeps a kernel hostname
  # that is already set instead of applying os-release DEFAULT_HOSTNAME.
  # The credential ranks below /etc/hostname (unlike systemd.hostname=), so
  # a hostname set with hostnamectl still wins. Keep in sync with
  # DEFAULT_HOSTNAME in files/os-release/os-release.sysupdate.in.
  kcmdline: >-
    systemd.set_credential=system.hostname:fdms-????-????
    rw
    quiet splash
    mount.usrflags=ro
    mount.usrfstype=erofs
    systemd.verity_usr_options=panic-on-corruption
    lockdown=integrity
    module.sig_enforce=1
    systemd.firstboot=no
    rootflags=x-systemd.device-timeout=900
    zswap.max_pool_percent=35
    dm_verity.keyring_unsealed=1

config:
  install-commands:
  - |
    set -ex

    roothash=$(jq -r '(.[] | select(.type | match("^usr-.*-verity$"))).roothash' /usr-image/mini.repart.json)
    kver="$(ls -1 /usr/lib/modules | head -n1)"
    . /etc/os-release
    title="${PRETTY_NAME:-${NAME}}"
    ver='%{image-version}'

    esp='%{install-root}/efi'
    install -Dm644 "/usr/lib/modules/${kver}/vmlinuz" "${esp}/fdms/fdms_${ver}.vmlinuz"
    install -Dm644 "/usr/lib/modules/${kver}/initramfs.img" "${esp}/fdms/fdms_${ver}.initrd"

    initrds="initrd /fdms/fdms_${ver}.initrd"
    if [ -f /usr/lib/firmware/microcode.cpio ]; then
      install -Dm644 /usr/lib/firmware/microcode.cpio "${esp}/fdms/fdms_${ver}.ucode"
      # microcode must come first
      initrds="initrd /fdms/fdms_${ver}.ucode
    ${initrds}"
    fi

    write_entry() {
      # $1: output path, $2: title suffix, $3: sort-key, $4: extra cmdline
      mkdir -p "$(dirname "$1")"
      {
        echo "title ${title}${2}"
        echo "version ${ver}"
        echo "sort-key ${3}"
        echo "linux /fdms/fdms_${ver}.vmlinuz"
        echo "${initrds}" | sed 's/^ *//'
        echo "options %{kcmdline} usrhash=${roothash}${4:+ $4}"
      } > "$1"
    }

    write_entry "${esp}/loader/entries/fdms_${ver}.conf" "" "fdms-1" ""
    write_entry "${esp}/loader/entries/fdms-safe_${ver}.conf" " (safe mode)" "fdms-2-safe" "gnomeos.safe-mode=1"
    write_entry "${esp}/fdms-extra/fdms-live_${ver}.conf" " (live)" "fdms-0-live" "root=live:gnomeos"

    cat "${esp}/loader/entries/fdms_${ver}.conf"

  - |
    # The nvidia entry adds the nvidia initrd (see gnomeos/nvidia-modules/initrd.bst)
    case '%{arch}' in
      x86_64)
        ver='%{image-version}'
        esp='%{install-root}/efi'
        sed -e "s|^title \(.*\)$|title \1 (NVIDIA)|" \
            -e "s|^sort-key .*|sort-key fdms-0-nvidia|" \
            -e "s|^options \(.*\)$|options \1 gnomeos.nvidia-mode=1|" \
            "${esp}/loader/entries/fdms_${ver}.conf" > nvidia.conf
        # append the nvidia initrd after the last initrd line
        awk -v extra="initrd /fdms/fdms-nvidia_${ver}.initrd" '
          { lines[NR]=$0; if ($0 ~ /^initrd /) last=NR }
          END { for (i=1;i<=NR;i++) { print lines[i]; if (i==last) print extra } }' \
          nvidia.conf > "${esp}/fdms-extra/fdms-nvidia_${ver}.conf"
      ;;
    esac
