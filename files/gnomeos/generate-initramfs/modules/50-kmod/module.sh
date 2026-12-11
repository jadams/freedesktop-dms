BINARIES=(
    insmod
    depmod
    kmod
    lsmod
    modinfo
    modprobe
    rmmod
)

MODULES=(
    drivers/hid
    drivers/input/keyboard
    drivers/nvdimm
    drivers/gpu/drm
    drivers/md
    drivers/mmc
    fs/squashfs
    fs/overlayfs
    fs/erofs
    fs/exfat
    fs/btrfs
    drivers/nvme
    drivers/scsi
    drivers/pci/controller
    drivers/phy/qualcomm
    drivers/ufs/host
    drivers/clk/qcom
    # freedesktop-dms: built in on the freedesktop-sdk kernel but modular
    # with the CachyOS config (loop for the live ISO, USB boot media, TPM, ...)
    drivers/block
    drivers/cdrom
    drivers/ata
    drivers/virtio
    drivers/usb/host
    drivers/usb/storage
    drivers/char/tpm
    drivers/input/serio
    crypto
    lib/crypto
    fs/isofs
    fs/fat
    fs/nls
)

MODULES_BY_NAME=(
    crypto-sha256
    crypto-hmac
    crypto-xts
    crc32c
    pmic-glink
    pmic-glink-altmode
    fsa4480
    ptn36502
    libcomposite
    usb-f-ncm
    icc-osm-l3
    qrtr-smd
    spi-geni-qcom
    i2c-qcom-geni
    qcom-pon
    goodix-berlin-spi
)

install() {
    for b in "${BINARIES[@]}"; do
        install_file "/usr/bin/${b}"
    done

    for name in ${MODULES_BY_NAME[@]}; do
        for path in $(modinfo -k "${kernelver}" -b /usr -n "${name}"); do
            case "${path}" in
                /*)
                    install_file "${path}"
                    ;;
            esac
        done
    done

    for mod in "${MODULES[@]}"; do
        if [ -d "/usr/lib/modules/${kernelver}/kernel/${mod}" ]; then
            # freedesktop-dms: nouveau is left out of the initramfs. It pulls
            # in ~110M of NVIDIA GSP firmware (linux-firmware ships two GSP
            # versions), which does not fit the 240M ISO ESP. nouveau still
            # loads from /usr after switch-root; nvidia-open users get the
            # driver from the separate nvidia initrd.
            while IFS= read -r -d '' file; do
                install_file "${file}"
            done < <(find "/usr/lib/modules/${kernelver}/kernel/${mod}" -path '*/drm/nouveau' -prune -o -type f -print0)
        fi
    done

    while IFS= read -r -d '' line; do
        case "${line}" in
            *.firmware=*)
                firmware="${line##*.firmware=}"
                path="/usr/lib/firmware/${firmware}.xz"
                if [ -f "${path}" ]; then
                    install_file "${path}"
                else
                    echo "Ignoring missing ${path}"
                fi
                ;;
        esac
    done <"/usr/lib/modules/${kernelver}/modules.builtin.modinfo"

    install_files "/usr/lib/modules/${kernelver}"/modules.{builtin{,.bin,.alias.bin,.modinfo},order}
}
