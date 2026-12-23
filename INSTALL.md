# Installing freedesktop-dms

You need:

- A PC with UEFI and an x86-64-v3 CPU (Intel Haswell / AMD Zen 1 or newer)
  — a TPM 2.0 is recommended (with one, the disk is encrypted and unlocks by
  itself at boot) — **or** an Apple Silicon Mac (M1/M2, `aarch64`; see
  [Installing on Apple Silicon](#installing-on-apple-silicon-m1m2-macs) below).
- A USB stick of 8 GB or more. Everything on it is erased.

## Before you install: TPM and firmware

- **Do not clear the TPM** for the installation; the installer sets up what
  it needs. Clear it only if the installer reports a TPM error, and never if
  another system on the PC relies on it (Windows BitLocker would then ask for
  its own recovery key).
- Secure Boot must be **off** to boot the installer (step 3). Turning it back
  on with our keys is step 5, after the installation.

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
2. Pick the system's language, keyboard layout and time zone (the layout
   applies right away, so type your password with it), then create your
   account: full name, user name and password. Change them later with
   `sudo localectl set-locale LANG=…`, `sudo localectl set-x11-keymap …`
   and `sudo timedatectl set-timezone …`.
3. If the PC has a TPM 2.0, the installer shows a **recovery key**. Write it
   down and keep it somewhere safe: it unlocks the disk if the TPM ever
   refuses to (for example after a firmware update or a changed firmware
   setting).
4. When the installer is done, reboot and remove the USB stick.

The installed system updates with `systemd-sysupdate`: DMS's updater shows
new versions and installs them, or run `fdms-update`. It installs the update the way
`updatectl update` does, and when it can, downloads only the parts of `/usr` that changed. Optional
extensions are enabled with `sudo updatectl enable <feature> --now`, see
README.md, "Optional extensions".

## 5. Optional: turn Secure Boot back on, with freedesktop-dms's keys

> [!WARNING]
> Changing the firmware's Secure Boot keys can make a PC fail to boot or to
> update its firmware if done wrong. Only do this if you know how to undo it
> in your firmware's settings (turn Secure Boot off, or restore the factory
> keys).

The installed system carries its Secure Boot keys on its EFI partition, in
`/efi/loader/keys/`:

- `auto/`: freedesktop-dms's keys **plus Microsoft's**. Use this one: the
  firmware of graphics and network cards (option ROMs) is signed by
  Microsoft, and without Microsoft's key a PC can end up with no display or
  network until Secure Boot is turned off again.
- `private/`: freedesktop-dms's keys only.

The boot loader (systemd-boot) enrolls the `auto` keys for you whenever the
firmware is in **Setup Mode** (Secure Boot on, but no keys enrolled):

1. *Optional, but do it:* copy the keys somewhere safe, e.g. a USB stick, in
   case the EFI partition is ever lost: `cp -r /efi/loader/keys /run/media/…/`.
2. Reboot into the firmware settings and put Secure Boot in **Setup Mode**
   (also called "Clear Secure Boot keys", "Delete all keys" or "Reset to setup
   mode"). Save and reboot.
3. The boot loader shows `Enrolling secure boot keys from directory:
   \loader\keys\auto` with a warning and counts down for 15 seconds (any
   key cancels). Let it run: it enrolls the keys and reboots. If your
   firmware is already in Setup Mode when you install (some PCs come that
   way), this happens on the first boot of the installed system.
4. The PC now boots with Secure Boot on. Check with
   `bootctl status | grep -i "secure boot"` (it should say `enabled (user)`).

Systems installed from an ISO of nightly.20261215 or older do not show the
countdown: their boot menu is hidden and only lists the keys. Open it once with
`systemctl reboot --boot-loader-menu=30` and choose **Enroll Secure Boot
keys: auto** (it counts down the same way).

If the disk asks for the recovery key on the next boot, follow "TPM auto-unlock
stopped working" below once.

## If something changes later

### The firmware's Secure Boot keys were wiped or reset

A firmware update or "load default settings" can reset the Secure Boot keys to
the factory (Microsoft) ones. freedesktop-dms then does not boot while Secure
Boot is on (the firmware reports a security violation, or skips the entry).

- **Quick fix:** turn Secure Boot off in the firmware settings; the system
  boots as before.
- **To use Secure Boot again:** put the firmware in Setup Mode and enroll the
  keys from the boot menu as in step 5. The keys are still on the EFI
  partition, so the menu entries come back by themselves.
- **If the EFI partition lost them**, use your copy: most firmware settings
  can enroll keys from a file (look for "Enroll … from file", "Append key" or
  "Key management"); pick `PK.auth`, `KEK.auth` and `DB.auth` from the
  `auto` directory (enroll DB and KEK first, PK last). Or copy the directory
  back to `/efi/loader/keys/` and use step 5.

### TPM auto-unlock stopped working (the recovery key is asked for)

The TPM only releases the disk key while the boot looks like the one it was
sealed to. After any of these, the disk asks for the recovery key instead:

- the TPM was cleared (in the firmware settings, or by a firmware update),
- a firmware (BIOS) update, or the firmware settings were reset,
- Secure Boot keys were enrolled or changed.

Type the recovery key, log in, and seal the disk to the TPM again:

```sh
run0 /usr/lib/systemd/systemd-pcrlock remove-policy
run0 /usr/lib/systemd/systemd-pcrlock make-policy
run0 systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto /dev/disk/by-partlabel/root
```

The last command asks for the recovery key (or your current unlock key). The
next boot unlocks by itself again. (`remove-policy` and `make-policy`
recreate the TPM policy the disk is bound to, which is gone after a TPM clear
and outdated after a firmware change; `systemd-cryptenroll` then replaces the
disk's TPM slot with one bound to the new policy. The recovery key slot is
not touched.)

If you lost the recovery key: as long as the TPM still unlocks the disk, you
can add a new one (it unlocks with the TPM and prints the new key):
`run0 systemd-cryptenroll --unlock-tpm2-device=auto --recovery-key /dev/disk/by-partlabel/root`.

## Installing on Apple Silicon (M1/M2 Macs)

Apple Silicon support (`aarch64`, 16 KiB pages, with
[Aurora Silicon](https://github.com/aurora-silicon)'s kernel, Mesa, bootloaders
and `speakerguardd`) is designed to dual-boot alongside macOS using the
[Asahi Linux UEFI-only environment](https://asahilinux.org/docs/alt/policy/).

> [!WARNING]
> **Back up macOS before starting.** Never erase or repartition the internal
> disk manually: wiping the Apple stub container or APFS partitions requires a
> DFU restore from a second Mac. FileVault on macOS can stay enabled as long as
> there is enough free space inside the volume to shrink it (remove stale Time
> Machine local snapshots if macOS refuses to resize).

### 1. Provision the Asahi UEFI-only environment from macOS

From macOS, run the official Asahi installer and choose **"UEFI environment
only (m1n1 + U-Boot + ESP)"**:

```sh
curl https://alx.sh | sh
```

This shrinks macOS, creates the stub APFS container with `m1n1` stage 1, creates
a 500 MB EFI System Partition containing `m1n1/boot.bin` and the extracted
Apple `vendorfw/firmware.cpio` (Wi-Fi/Bluetooth blobs), and leaves the remaining
region as unallocated free space.

The Asahi installer is still used here because Aurora Silicon's has no
UEFI-only option yet. The installed system replaces its `boot.bin` with Aurora's
on the first boot.

### 2. Download the `aarch64` ISO and write it to USB

Published nightly `aarch64` ISOs live alongside the `x86_64` ISO (branch test
builds on `aurora-aarch64` also upload `fdms-aurora-aarch64-iso` as a GitHub
Actions artifact):

- <https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/freedesktop-dms-nightly-aarch64.iso>
- checksum: [`freedesktop-dms-nightly-aarch64.iso.sha256`](https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/freedesktop-dms-nightly-aarch64.iso.sha256)
- version: [`VERSION-aarch64`](https://objectstorage.us-ashburn-1.oraclecloud.com/n/idukaimbkkoi/b/fdms/o/nightly/iso/VERSION-aarch64)

Write the ISO raw to the USB stick (same as step 2 above, e.g. from macOS):

```sh
sha256sum -c freedesktop-dms-nightly-aarch64.iso.sha256
diskutil unmountDisk /dev/diskN
sudo dd if=freedesktop-dms-nightly-aarch64.iso of=/dev/rdiskN bs=4m
```

### 3. Boot the installer from USB

1. Power off the Mac, plug in the USB stick, and hold the power button until
   "Loading startup options" appears.
2. Select the Asahi UEFI-only boot entry. U-Boot scans USB media and chainloads
   the stick's `EFI/BOOT/BOOTAA64.EFI` (`systemd-boot`) and the Aurora 16K UKI.
3. During initramfs boot, `asahi-vendorfw` mounts the internal Asahi ESP by
   `/proc/device-tree/chosen/asahi,efi-system-partition` and unpacks
   `vendorfw/firmware.cpio` to `/run/vendorfw` so Wi-Fi and Bluetooth work in
   the live session.

### 4. Install into free space (with passphrase FDE)

When booted on a provisioned Apple Silicon Mac, the installer automatically
enters **Asahi free-space mode**:

- It refuses to erase the internal disk and preserves macOS, the stub APFS
  container, and `m1n1/` + `vendorfw/` on the existing Asahi ESP.
- It creates the A/B `/usr` (EROFS + dm-verity) and encrypted root (LUKS2 +
  Btrfs) partitions strictly inside the unallocated free space, and installs
  `systemd-boot` and the UKI onto the existing Asahi ESP.
- Because Apple Silicon has no TPM 2.0 and no UEFI Secure Boot, the installer
  prompts for a **disk encryption passphrase** (typed on every boot) and
  displays a one-time **ModHex recovery key** — write it down and keep it safe.
- Skip step 5 (Secure Boot): Secure Boot enrollment does not apply on Apple
  Silicon.

### 5. Updates and Apple Silicon maintenance

- **OS updates:** `fdms-update` / `updatectl` pulls `aarch64` `systemd-sysupdate`
  images from the same update server as `x86_64`.
- **Early-boot stack (`aura`, Aurora's `m1n1`, + DTBs + U-Boot):** On installed boots,
  `asahi-update-m1n1.service` refreshes `<ESP>/m1n1/boot.bin` whenever an OS
  update brings a newer `aura`, U-Boot, or kernel DTB set (keeping
  `boot.bin.old` as a backup) and strictly refuses to auto-downgrade if you roll
  back to an older `/usr` slot. To opt out, set `M1N1_UPDATE_DISABLED=1` in
  `/etc/default/update-m1n1`.
- **Audio & speaker protection:** `speakerguardd` protects the speakers with this
  Mac's own Apple tuning. If the tuning is missing, `aurora-speaker-upgrade`
  downloads it (about 26 MB) from Apple's servers at boot. Until protection runs,
  the kernel keeps the speakers at a safe, quiet level. To see which state the
  Mac is in: `/usr/libexec/speakerguardd-v2/speakerguardd-gate explain`.
- **GPU in Flatpak apps:** Flathub's Mesa does not have the driver for the Aurora
  kernel yet, so Flatpak apps render on the CPU.
- **Vendor firmware refresh:** If macOS is updated and you need to re-extract
  vendor firmware, run `sudo asahi-fwupdate`.
