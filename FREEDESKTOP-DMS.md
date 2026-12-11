# freedesktop-dms

A fork of [gnome-build-meta](https://gitlab.gnome.org/GNOME/gnome-build-meta)
(GNOME OS) that keeps its image-based design: immutable erofs `/usr` with
dm-verity, A/B `systemd-sysupdate`, and signed sysexts. On top of that it
changes three things:

| GNOME OS | freedesktop-dms |
|---|---|
| GNOME Shell + GDM | [niri](https://github.com/YaLTeR/niri) + DankMaterialShell (packaged as `dux-shell`), greetd + `dms-greeter` |
| freedesktop-sdk kernel, rebuilt and re-signed | **prebuilt** `linux-cachyos-eac` from the CachyOS repos |
| NVIDIA kmods built from the `.run` | **prebuilt** `linux-cachyos-eac-nvidia-open` |
| Signed UKI | Type #1 BLS entries that boot CachyOS's own signed `vmlinuz` |

The desktop elements come from
[zirconium-hawaii](https://github.com/zirconium-dev/zirconium-hawaii), which
is a bootc image and not a sysupdate one.

## Layout

- `elements/fdms/kernel/`: the prebuilt CachyOS EAC kernel, headers and
  nvidia-open. `components/linux.bst` in the freedesktop-sdk junction is
  overridden to point at it.
- `elements/fdms/desktop.bst`: the desktop stack that replaces
  `core/meta-gnome-core-{shell,apps}.bst` in `gnomeos-deps/deps.bst`.
- `elements/fdms/{desktop,deps,core,cli,config}/`: elements ported from
  zirconium-hawaii (niri, quickshell, DMS, Qt 6, greetd, …).
- `elements/fdms/session.bst`, `files/fdms/`: greetd/greeter PAM and config.
- `elements/gnomeos/` keeps its upstream name to keep the diff small. Its
  boot chain (`signed-boot.bst`, `live-image.bst`, `update-images*.bst`,
  `efi-keys.bst`) has been reworked as described below.

## Building

```sh
just generate-keys      # or: make -C files/boot-keys IMPORT_MODE=snakeoil (testing only)
just iso                # out/iso/disk.iso
just update-images      # out/update-images/ (sysupdate folder)
```

## The CachyOS EAC kernel

`linux-cachyos-eac` is CachyOS's kernel for Easy Anti-Cheat Linux v2. Its
constraints shape the whole boot chain:

- **Module signing is forced** (`MODULE_SIG_FORCE`). Modules are signed with a
  throwaway key generated at build time, and MOK keys are not trusted. Nothing
  can be rebuilt or re-signed, so:
  - `gnomeos/initramfs/signed-modules.bst` copies the modules unchanged.
  - NVIDIA modules must come from `linux-cachyos-eac-nvidia-open`.
  - DKMS and out-of-tree modules cannot load.
- **`vmlinuz` is Authenticode-signed** by the CachyOS EAC CA. It is booted
  unmodified so EAC can trust it. `efi-keys.bst` enrolls
  `cachyos-eac-ca.der` into `db` next to our own DB certificate.
  systemd-boot (signed with our DB key) then loads the kernel through
  firmware/shim verification. The kernel carries SBAT, so shim accepts it.
- **Lockdown is forced** (`LOCK_DOWN_KERNEL_FORCE_INTEGRITY`).
- **Default hostname "cachyos"** is compiled in. The BLS entries pass the
  `system.hostname` credential (`fdms-????-????`) so systemd replaces it.
  `/etc/hostname` still takes precedence.
- **Lockstep versions:** kernel, headers, nvidia-open and the NVIDIA userspace
  (`gnomeos-deps/nvidia-drivers.bst`, which now builds userspace only) must
  always move together. Run `just bump-kernel`.
- **Mirror churn:** `mirror.cachyos.org` only keeps the latest package.
  `archive.cachyos.org` is set as a mirror in `include/mirrors.yml`, but it is
  pruned. Expect fetches to fail after a CachyOS update until you bump.

## Boot chain: what differs from GNOME OS

`gnomeos/signed-boot.bst` installs these into the ESP:

```
/fdms/fdms_<ver>.vmlinuz                    CachyOS-signed kernel, untouched
/fdms/fdms_<ver>.initrd                     our initramfs
/fdms/fdms_<ver>.ucode                      microcode
/fdms/fdms-nvidia_<ver>.initrd              (nvidia-driver feature) nvidia-open modules and GSP firmware
/loader/entries/fdms_<ver>[+tries].conf     default entry (boot counting on update)
/loader/entries/fdms-safe_<ver>.conf        safe mode
/loader/entries/fdms-nvidia_<ver>[+tries].conf  (nvidia-driver feature) sorts first, adds gnomeos.nvidia-mode=1
```

**Security trade-offs compared with the UKI:**
- The kernel command line, including `usrhash=`, and the initrd are not
  signed.
- There are no signed PCR policies and no pcrlock. Instead, the installer and
  `files/secure-repart-config/main/50-root.conf` bind the LUKS root key to
  **PCR 7**, the Secure Boot state.
- The AppArmor addon is gone.

Sysext dm-verity signatures go through `dm_verity.keyring_unsealed=1` and the
key in `voa/freedesktop-dms/`, as in GNOME OS. The EAC kernel also checks
the platform keyring (`DM_VERITY_VERIFY_ROOTHASH_SIG_PLATFORM_KEYRING`).

**NVIDIA:** the NVIDIA initrd does not fit the 240 MB ESP on the ISO. Install,
then run `updatectl enable nvidia-driver` (or `systemd-sysupdate features
--enable nvidia-driver`) and update.

## Initramfs differences

`files/gnomeos/generate-initramfs/modules/50-kmod/module.sh`:
- **Adds** `drivers/block`, `cdrom`, `ata`, `virtio`, `usb/{host,storage}`, `char/tpm`,
  `crypto`, `fs/{isofs,fat,nls}`. The freedesktop-sdk kernel builds these in;
  linux-cachyos-eac ships them as modules. Without `loop.ko`, the live ISO
  cannot find `/usr`.
- **Drops** `drm/nouveau`. It pulls in ~110 MB of GSP firmware, and the
  initrd then does not fit the 240 MB ISO ESP. nouveau loads from `/usr`
  after switch-root.

## Live ISO session

GNOME OS gets its live user from GDM + gnome-initial-setup. Here,
`fdms-live-setup.service` (only on `root=live:gnomeos`) creates a
passwordless `live` user. greetd (`/usr/libexec/fdms-greetd`) then logs it
straight into `niri-session`. Installed systems get the dms-greeter.

The installer UI opens through the user unit `fdms-installer.service`
(`graphical-session.target`, only when `/run/gnomeos/is-live` exists),
because niri does not run GNOME OS's XDG autostart file. It is also
listed in the DMS launcher.

The installer asks for the first user account (full name, username,
password). GNOME OS leaves this to gnome-initial-setup. The daemon method
`InstallWithUser` creates the account in `wheel` once the live root has
been moved to the target disk. The passwordless `live` user is copied
along with that root, so it is locked at once, and
`fdms-remove-live-user.service` deletes it on the first boot of the
installed system.

## Default niri / DMS config

Adapted from [zirconium-dev/zdots](https://github.com/zirconium-dev/zdots)
(Apache-2.0) in `elements/fdms/niri-defaults.bst`:
- `/usr/share/fdms/niri/fdms.kdl`: system binds, layout, input and window
  rules.
- `/usr/share/fdms/user-defaults/`: `~/.config/niri/config.kdl` (includes
  the system file, DMS's `dms/*.kdl` and an optional `local.kdl`), DMS
  settings, and GTK/Qt/foot colours.

The user unit `fdms-user-defaults.service` copies the user part into `$HOME`
once, before niri starts. It never overwrites files, unlike zirconium's
chezmoi setup.

## Testing in a VM

niri normally refuses software (llvmpipe) rendering.
`patches/niri/allow-software-rendering-in-vms.patch` adds an opt-in, and
`60-fdms-niri-vm.sh` (a user environment generator) turns it on only
inside VMs. GPU-less VMs (plain virtio-vga, LXD's default) therefore still
get a working, if slow, session. A virgl GPU is faster:

```sh
qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -m 8G -smp 4 \
  -drive if=pflash,format=raw,readonly=on,file=OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file=OVMF_VARS_4M.fd \
  -cdrom out/iso/disk.iso -device virtio-vga-gl -display gtk,gl=on
```

In LXD, Secure Boot has to be off (`-c boot.mode=uefi-nosecureboot`),
because the ISO is signed with our own keys.

## Updates

The `.transfer` files use `@sysupdate-url@`, which is filled from
`sysupdate-url` in `project.conf`. That is still a placeholder
(`https://example.invalid/...`); set it before publishing anything.

## Known gaps / TODO

- Not yet verified on hardware: EAC acceptance of this boot chain, TPM PCR 7
  unlock, and the dm-verity unsealed keyring on this kernel.
- The installer keeps its GNOME icon and internal `org.gnome.Installer` names.
- `deps-devel.bst` (devel sysext) still pulls the GNOME developer tools.
- The installer is not yet tested end to end (install, reboot, TPM unlock).
- x86_64 only. The CachyOS packages are generic x86-64, even in the v3 repo.
