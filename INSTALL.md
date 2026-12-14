# Installing freedesktop-dms

You need:

- A PC with UEFI and an x86-64-v3 CPU (Intel Haswell / AMD Zen 1 or newer).
  A TPM 2.0 is recommended: with one, the disk is encrypted and unlocks by
  itself at boot.
- A USB stick of 8 GB or more. Everything on it is erased.

## 1. Download the ISO

The ISO is published at a fixed address and replaced by each ISO build:

- <https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/freedesktop-dms-nightly-x86_64.iso>
- its checksum: [`freedesktop-dms-nightly-x86_64.iso.sha256`](https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/freedesktop-dms-nightly-x86_64.iso.sha256)
- the version it contains: [`VERSION`](https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/VERSION)

Check the download (in the directory you downloaded both files to):

```sh
sha256sum -c freedesktop-dms-nightly-x86_64.iso.sha256
```

(Or build it yourself: `just iso` writes `out/iso/disk.iso`, see README.md.)

## 2. Write it to the USB stick

The ISO must be written to the stick as a raw image, byte for byte. Tools
that copy the ISO's files onto a stick (Rufus in "ISO image mode", Ventoy,
"Startup Disk Creator"-style file copies) produce a stick that does not boot
the installer.

### Linux, with GNOME Disks

1. Open Disks and select the USB stick on the left.
2. In the menu (⋮), choose **Restore Disk Image…**, pick the ISO and
   **Start Restoring**.

### Linux or macOS, with `dd`

Find the stick's device name. Be sure it is the stick: `dd` overwrites
whatever device you give it without asking.

```sh
lsblk -o NAME,SIZE,MODEL,TRAN    # Linux: the stick shows TRAN "usb", e.g. sdb
diskutil list                    # macOS: e.g. /dev/disk4 (external, physical)
```

Unmount it, then write the image (replace `sdX` / `diskN`):

```sh
# Linux
sudo umount /dev/sdX?*
sudo dd if=freedesktop-dms-nightly-x86_64.iso of=/dev/sdX bs=4M oflag=direct conv=fsync status=progress

# macOS (rdiskN is much faster than diskN)
diskutil unmountDisk /dev/diskN
sudo dd if=freedesktop-dms-nightly-x86_64.iso of=/dev/rdiskN bs=4m
```

### Windows, macOS or Linux, with balenaEtcher

Install [balenaEtcher](https://etcher.balena.io/), choose **Flash from
file**, pick the ISO, select the USB stick and **Flash!**.

### Windows, with Rufus

Open [Rufus](https://rufus.ie/), select the stick and the ISO and press
**START**. When Rufus asks how to write the image, choose **Write in DD Image
mode**.

## 3. Boot the installer

1. **Turn Secure Boot off** in the firmware (BIOS/UEFI) settings. The ISO is
   signed with freedesktop-dms's own keys, which a PC's firmware does not
   trust out of the box; you can turn Secure Boot back on with those keys
   after installing (step 5).
2. Plug in the stick and open the firmware's boot menu (usually F12, F11,
   F10, F8 or Esc right after power on), then pick the USB stick (its UEFI
   entry).

The live session starts by itself, and the installer opens.

## 4. Install

1. Pick the disk to install to. **Everything on it is erased.**
2. Create your account: full name, user name and password.
3. If the PC has a TPM 2.0, the installer shows a **recovery key**. Write it
   down and keep it somewhere safe: it unlocks the disk if the TPM ever
   refuses to (for example after a firmware update or a changed firmware
   setting).
4. When the installer is done, reboot and remove the USB stick.

The installed system updates itself (`systemd-sysupdate`). Optional
extensions are enabled with `sudo updatectl enable <feature> --now`, see
README.md, "Optional extensions".

## 5. Optional: turn Secure Boot back on, with freedesktop-dms's keys

> [!WARNING]
> Changing the firmware's Secure Boot keys can make a PC fail to boot or to
> update its firmware if done wrong. Only do this if you know how to undo it
> in your firmware's settings.

1. Let the TPM accept the new Secure Boot state; without this the disk asks
   for the recovery key at the next boot:

   ```sh
   run0 /usr/lib/systemd/systemd-pcrlock unlock-secureboot-policy
   ```

2. In the firmware settings, put Secure Boot in **Setup Mode** (sometimes
   called "Clear Secure Boot keys" or "Reset to setup mode"), and reboot.
3. The boot menu now has two extra entries to enroll freedesktop-dms's keys.
   Choose **default**: it keeps Microsoft's keys too, so firmware
   components of graphics and other cards (option ROMs) still load.
   "private" leaves them out and can leave a PC without a display or
   network at boot.
4. Wait for the enrollment to finish (about 15 seconds) and let the PC boot.
5. Lock the TPM policy to the new Secure Boot state again:

   ```sh
   run0 systemctl enable --now systemd-pcrlock-secureboot-policy.service
   ```
