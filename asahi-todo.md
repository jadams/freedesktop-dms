# asahi-todo — installing freedesktop-dms on an M1 MacBook Air (with FDE)

Research notes + work list, 2026-12-19. Branch state: `asahi-aarch64` @
`eb5eb6890` (Asahi 16K kernel, vendorfw initrd, ARM64 CI, fuse2 aarch64 fix).
Nothing here is verified on hardware yet — CI's boot test is x86_64-only
(`.github/workflows/build.yml`, "Boot test" step gated on `BUILD_ARCH ==
"x86_64"`), and aarch64 builds only upload the `fdms-asahi-aarch64-iso`
artifact from branch runs.

## The short version

- The M1 boot chain is **not** standard UEFI: iBoot2 → m1n1 stage 1 (installed
  from recoveryOS by the Asahi installer, machine-key-signed, immutable) →
  m1n1 stage 2 + DTBs + U-Boot from `<ESP>/m1n1/boot.bin` → U-Boot (UEFI
  services + hardware-patched DTB) → `<ESP>/EFI/BOOT/BOOTAA64.EFI` → kernel.
- Patch 0016 already fits this: systemd-bootaa64.efi direct (no shim/SB),
  `DEVICETREES=()` so m1n1's DTB survives, and the `50-asahi-vendorfw`
  initramfs module implements the documented vendor-firmware fallback (read
  `/chosen/asahi,efi-system-partition` → mount ESP → unpack
  `vendorfw/firmware.cpio` → `firmware_class.path=/run/vendorfw`).
- **Two things block a real install today:**
  1. The proto-installer is whole-disk: `systemd-repart --empty=require`
     refuses a provisioned disk and the UI offers to *erase* it — on an M1
     that destroys macOS + the stub container + m1n1 stage 1 (DFU restore
     needed). It also can't target free space and doesn't write the bootloader
     onto the existing Asahi ESP.
  2. **FDE on the Linux side is impossible today:** the installer encrypts
     only with a TPM (`Encrypt=key-file+tpm2`, proto-installer
     `daemon/main.rs:257-270`), and M1s have no TPM (no fTPM either; the SEP
     is not a TPM). Without one it writes `Encrypt=off`.
- FileVault on the macOS side is fine and orthogonal: the Asahi installer has
  no FileVault handling at all, never touches macOS volumes, and APFS container
  resize (its "make free space" step) works with FileVault on given free space
  inside the volume. Back up anyway; early-2022 Asahi had FileVault trouble
  and some third-party guides still say to disable it temporarily.

## Recommended install path (Asahi-endorsed)

Per the distribution guidelines (https://asahilinux.org/docs/alt/policy/):

1. On the MBA: back up, then run `curl https://alx.sh | sh` from macOS and
   pick **"UEFI environment only (m1n1 + U-Boot + ESP)"**. It resizes macOS,
   creates the stub APFS container (~2.5 GB: iBoot2 + RecoveryOS + m1n1 stage 1
   as fuOS kernel) + a 500 MB ESP containing `m1n1/boot.bin` and
   `vendorfw/firmware.cpio` (extracted from the IPSW), installs m1n1 stage 1
   via the 1TR recovery step, and leaves the rest as free space. The UEFI-only
   U-Boot is built with `preboot=usb start` + bootmenu, so it boots USB media.
2. dd the fdms aarch64 ISO (CI artifact, or local `bst` build with
   `arch=aarch64`) to USB raw. U-Boot chainloads the ISO's
   `EFI/BOOT/BOOTAA64.EFI` (systemd-boot) → UKI → Asahi kernel. The ISO is a
   GPT+ESP image with an El Torito header (`systemd-repart --el-torito`), so
   raw `dd` is the right way to write it (same as x86).
3. Install fdms **into the free space only** — this step does not exist yet
   (see TODO 1). Until then it is manual/scripted, developer territory.
4. FDE: needs the passphrase-LUKS installer mode (TODO 2). There is no
   hardware shortcut on M1.
5. After install, package the Asahi userspace bits (TODO 3-5) or the desktop
   is not really usable (no speaker protection chain, no way to update the
   early boot stack).

Alternative paths:

- **Image-based** (what Fedora Asahi Remix does): fork asahi-installer + host
  an fdms template (boot.img/root.img, zip-streamable) + `installer_data.json`
  entry; the installer writes the image into free space and copies vendorfw.
  Less installer surgery, but fdms would have to build full disk images
  instead of a live ISO, lose the live-session installer UX, and Asahi
  explicitly discourages this flow for workstation distros.
- **Tethered/proxy boot** (m1n1 over USB-C from a second machine): kernel dev
  and first-boot debugging only (https://asahilinux.org/docs/sw/tethered-boot/).
- **If you just want working M1 Linux now:** Fedora Asahi Remix via alx.sh is
  the proven path — but it also has no FDE (community tools AsahiLocker /
  asahi-encrypt add LUKS in-place afterwards; not a model for fdms — see TODO 2).

## TODO

### P0 — blocks installing at all

- [ ] **1. Asahi mode for the proto-installer.** Three conflicts with the
      Asahi model, each needing an explicit mode:
      - Target the **free region** left by the Asahi installer, never the
        whole disk. Upstream `installer.py` warns on partitioned disks and
        offers `EraseDiskAlertDialog`; the daemon runs
        `systemd-repart --empty=require` on the whole device. On a provisioned
        M1 that refuses or wipes everything (DFU restore). Never resize or
        rearrange APFS containers from inside fdms.
      - Write `EFI/BOOT/BOOTAA64.EFI` (systemd-bootaa64.efi) + the UKIs
        (`EFI/Linux/gnomeos_*.efi` + `.extra.d`) into the **existing Asahi
        ESP** — that's where U-Boot looks (no EFI variable services; the
        default boot path is the only option). Keep `vendorfw/` and `m1n1/`
        on that ESP intact.
      - Decide the /efi + data partition layout for the free region (A/B usr
        erofs + verity, root btrfs) without colliding with the provisioned
        partitions; repart can't natively target an arbitrary free region —
        may need a container/loop approach or a pre-created target partition.
- [ ] **2. Passphrase LUKS2 FDE (no TPM).** `systemd-repart`'s `Encrypt=`
      takes only `off`/`key-file`/`tpm2`/`key-file+tpm2` — no passphrase
      mode. Workable pattern (documented in repart's `--key-file` man page:
      "useful for setting up encrypted partitions during early first boot
      that receive their user-supplied password only in a later setup step"):
      - installer UI asks for a passphrase (+ confirmation),
      - repart creates the root container with the empty-key
        `Encrypt=key-file` form,
      - `cryptsetup luksAddKey` with the user's passphrase at install time
        (and remove the empty keyslot),
      - add a ModHex recovery-key slot, shown once (INSTALL.md already has the
        "TPM auto-unlock stopped working" recovery story to adapt),
      - crypttab entry so the initramfs's `systemd-cryptsetup` prompts at
        boot — verify the GNOME OS initramfs/UKI path supports a prompt
        (no Plymouth password agent today on this stack; `50-plymouth` and
        `50-tpm2` modules exist upstream),
      - no auto-unlock is possible (no TPM to seal to, no pcrlock); every
        boot types the passphrase. Keep `no_read_workqueue`/`no_write_workqueue`
        + 4K sectors (patch 0013) for the aarch64 root too.
      - Prior art / open decisions in the same design space:
        https://github.com/projectbluefin/utah/issues/1405 (passphrase-only
        vs TPM, recovery key, initramfs support).
      - In-place encryption after install (AsahiLocker-style) is **not** a
        fallback for fdms: A/B erofs + dm-verity + LUKS-under-btrfs is far
        more entangled than Fedora's GRUB layout.

### P1 — needed for a usable desktop

- [ ] **3. Audio enablement.** M1 MBA speakers are "linux-asahi (notes)" in
      the feature table — the note is an lsp-plugins bug that **can physically
      damage speakers** without the Asahi audio chain. Package
      `asahi-audio` (wireplumber config + LV2 plugins) and `speakersafetyd`
      for aarch64, or audio is not "working". (Guidelines require these.)
- [ ] **4. Early-boot stack updates.** From m1n1 stage 2 on, the OS owns
      m1n1/U-Boot/DTBs. fdms doesn't package any of them yet:
      - DTBs are built by `elements/fdms/kernel/linux-asahi.bst`
        (`dtbs_install`) but never reach `<ESP>/m1n1/boot.bin` (the
        `update-m1n1`-style concatenation: m1n1.bin + DTBs + gzipped
        u-boot-nodtb.bin). Without this, DT fixes need a re-provision.
      - Package m1n1 + Asahi u-boot (`asahi-releng` branch) so the ESP's
        boot.bin can be refreshed by sysupdate; never auto-downgrade it
        (newer DTs on older machines are the forward-compat story).
- [ ] **5. Rest of the guideline package set** (aarch64): `asahi-scripts` or
      equivalent config presets, `asahi-firmware` (+lzfse). `tiny-dfr` is N/A
      on the MBA (no Touch Bar); TouchID remains unsupported platform-wide.

### P2 — verification & shipping

- [ ] **6. First hardware boot + CI coverage.** The aarch64 ISO has never
      booted anywhere (not QEMU, not hardware). Add an aarch64 boot test (or
      at least a documented hardware test procedure + result log), then run
      the checklist below on the MBA and file/fix what breaks.
- [ ] **7. Ship aarch64 ISOs.** Publishing is main-only and the nightly URL
      in INSTALL.md is x86_64; branch aarch64 ISOs expire after 7 days.
      Decide how aarch64 images get published (separate bucket path /
      `fdms-asahi-aarch64-iso` naming) and document the M1 install flow in
      INSTALL.md (it currently says "x86-64-v3 CPU" and nothing about M1).
- [ ] **8. aarch64 sysupdate images.** `just update-images` / the
      `update-images.bst` build and `publish-sysupdate.sh` have aarch64
      handling (`desync_arch=arm64`) but nothing is published from the
      branch; updates on an installed M1 system depend on this.

## M1 MacBook Air first-boot verification checklist

Run after booting the aarch64 ISO via the UEFI-only environment:

- [ ] USB boot: U-Boot bootmenu finds the ISO's `BOOTAA64.EFI`; systemd-boot
      loads the UKI; kernel takes m1n1's hardware-patched DTB via UEFI FDT
      (nothing embedded — `DEVICETREES=()`).
- [ ] `nvme-apple` present in the initramfs (it's `=m` in asahi.config;
      covered by the `drivers/nvme` entry in gnome-build-meta's 50-kmod, with
      `APPLE_RTKIT`/`APPLE_SART` deps via the new `drivers/soc/apple`
      addition) — internal disk visible in the live session.
- [ ] `asahi-vendorfw` service: finds the ESP by PARTUUID within its 10 s
      wait, unpacks `firmware.cpio` to `/run/vendorfw`.
- [ ] Wi-Fi associates (brcmfmac + vendorfw blobs); Bluetooth pairs.
- [ ] Display via DCP (Rust `drm/asahi`), brightness works.
- [ ] Keyboard/trackpad/KB-backlight (macsmc et al.), battery info (needs
      kernel ≥ 7.1 — asahi-7.3.x OK).
- [ ] Audio: expect **broken/unsafe** until TODO 3 (no speaker protection).
- [ ] Installer behavior: expect it to refuse or offer to erase — do **not**
      erase on a provisioned machine (DFU restore).
- [ ] 16K-page spot checks: anything that mmaps with 4K assumptions
      (fdms already excludes scx-scheds/jemalloc for this reason).
- [ ] No TPM/Secure Boot surprises: `systemd-analyze has-tpm2` false,
      install writes `Encrypt=off` until TODO 2 lands.

## Platform invariants (don't regress these)

1. Boot chain: iBoot2 → m1n1 s1 (immutable, 1TR-installed, machine-signed) →
   m1n1 s2 + DTBs + U-Boot from `<ESP>/m1n1/boot.bin` → U-Boot → any arm64
   EFI binary at `<ESP>/EFI/BOOT/BOOTAA64.EFI`. Docs:
   https://asahilinux.org/docs/alt/boot-process-guide/
2. ESP must be on internal NVMe; one ESP per OS; PARTUUID reaches Linux as
   `/chosen/asahi,efi-system-partition`. No EFI variable runtime services —
   boot config is files, not `efibootmgr`.
3. Wi-Fi/BT need `vendorfw/firmware.cpio` on the ESP (IPSW-extracted,
   non-redistributable). "Boots but no Wi-Fi" on M1/M2 is almost always
   missing vendorfw, not a driver problem. Spec:
   https://asahilinux.org/docs/platform/open-os-interop/
4. No TPM 2.0, no fTPM, no Secure Boot/shim on Apple Silicon. TPM-sealed
   unlock designs are impossible here; UKIs are effectively unsigned.
5. Free-space-only rule: a fdms installer may only use the free space the
   Asahi installer leaves. Touching any APFS container or provisioned
   partition = DFU restore.
6. The OS owns the early boot stack from stage 2 on (m1n1 s2, U-Boot, DTBs);
   keep the ESP's copies current, never auto-downgrade.
7. 16 KiB pages: check per-package for 4K assumptions.

## FileVault / dual-boot notes

- FileVault on the macOS side: no interaction with the Asahi install flow;
  macOS stays encrypted. The Linux side is **unencrypted** until TODO 2.
- The Asahi installer resizes the macOS APFS container to make free space;
  that works with FileVault on given free space inside the volume (Time
  Machine local snapshots / pending upgrades can block it — the FAQ's usual
  suspects). Take a backup first regardless.
- If the disk is ever wiped by mistake: the Mac needs a DFU restore (second
  machine + Apple Configurator / `dfu` tooling) — this is why invariant 5
  exists.

## References

- Boot process: https://asahilinux.org/docs/alt/boot-process-guide/
- Open OS interop (ESP model, vendorfw spec): https://asahilinux.org/docs/platform/open-os-interop/
- Distribution guidelines: https://asahilinux.org/docs/alt/policy/
- M1 feature support (MacBook Air 2020 table): https://asahilinux.org/docs/platform/feature-support/m1/
- FAQ: https://asahilinux.org/docs/project/faq/
- Tethered boot (dev): https://asahilinux.org/docs/sw/tethered-boot/
- Asahi installer + templates: https://github.com/AsahiLinux/asahi-installer ,
  https://github.com/AsahiLinux/asahi-installer-data
- Prior art (LUKS design decisions): https://github.com/projectbluefin/utah/issues/1405 ,
  https://github.com/doug445/AsahiLocker (in-place LUKS for Fedora Asahi; not applicable to fdms layout)
- Repo side: `patches/gnome-build-meta/0016-Support-aarch64-and-Apple-Silicon-Asahi-boot.patch`,
  `elements/fdms/kernel/linux-asahi.bst`, `elements/gnome-build-meta.bst`
  (arch-conditional kernel override), `.github/workflows/build.yml` (ARM64 CI)