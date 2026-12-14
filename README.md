# freedesktop-dms

GNOME OS ([gnome-build-meta](https://gitlab.gnome.org/GNOME/gnome-build-meta))
with its image-based design kept: immutable erofs `/usr` with dm-verity, A/B
`systemd-sysupdate`, signed UKIs and sysexts. It changes two things:

| GNOME OS | freedesktop-dms |
|---|---|
| GNOME Shell + GDM | [niri](https://github.com/YaLTeR/niri) + DankMaterialShell (packaged as `dux-shell`), greetd + `dms-greeter` |
| freedesktop-sdk kernel | the **CachyOS kernel built from source** (`linux-cachyos`: EEVDF + CachyOS tweaks, Clang ThinLTO, x86-64-v3) |

Everything else in the boot chain is GNOME OS's: a signed UKI with signed
PCR policies, modules signed with our own key, NVIDIA kernel-open built
from the `.run`, and the apparmor/nvidia/live UKI addons.

The desktop elements come from
[zirconium-hawaii](https://github.com/zirconium-dev/zirconium-hawaii), which
is a bootc image and not a sysupdate one.

## Layout

This repository is not a fork: gnome-build-meta is a BuildStream junction,
and every difference from upstream is in one of four places.

| What | Where |
|---|---|
| Changes to GNOME OS, one patch per change | `patches/gnome-build-meta/*.patch` |
| GNOME OS elements replaced by ours | `overrides:` in `elements/gnome-build-meta.bst` (the package set `gnomeos-deps/deps.bst` → `fdms/deps.bst`, and both freedesktop-sdk junctions) |
| Files laid over gnome-build-meta that are not patches | `overlay/gnome-build-meta/`: the signing keys and their tooling (`files/boot-keys`, keys gitignored) and `include/image-version.yml` (written by CI) |
| Everything we add | `elements/fdms/`, `files/fdms/` |

- `elements/freedesktop-sdk.bst` is our copy of gnome-build-meta's junction,
  plus `components/linux.bst` → `fdms/kernel/linux-cachyos.bst` (the CachyOS
  kernel, `files/fdms/kernel/`).
- `elements/fdms/deps.bst` is the image's package list: gnome-build-meta's
  `gnomeos-deps/deps.bst` with GNOME Shell and apps replaced by
  `fdms/desktop.bst`.
- `elements/fdms/{desktop,deps,core,cli,config}/`: elements ported from
  zirconium-hawaii (niri, quickshell, DMS, Qt 6, greetd, …).
- `elements/fdms/session.bst`, `files/fdms/`: greetd/greeter PAM and config,
  the live session.
- Inside gnome-build-meta, element and file names stay `gnomeos*` to keep
  the patches small.

### Updating gnome-build-meta

`.github/scripts/update-gnome-build-meta.sh` does it weekly (see "Keeping
up to date"): the junction ref, the patches refreshed against the new base,
`elements/freedesktop-sdk*.bst` and `elements/plugins/` regenerated from
gnome-build-meta's (`utils/sync-junctions.py`), and the bst2 image of CI
(`.github/bst2-image`). Two things stay manual:

- **A patch that no longer applies.** The script opens an issue naming it.
  Rebase it in a gnome-build-meta checkout at the new commit
  (`git am --3way patches/gnome-build-meta/*.patch`, fix, `git am
  --continue`, then `git format-patch --zero-commit --no-signature --numbered
  -o patches/gnome-build-meta <new commit>..HEAD`) and commit it; the next run
  takes the update.
- **The package set.** Compare `fdms/deps.bst` against the new
  `gnomeos-deps/deps.bst` when reviewing the pull request.

## Package set

The desktop matches zirconium's core/desktop set (see
`zirconium-hawaii/SOFTWARE.md`):
- **From zirconium:** niri, xwayland-satellite, quickshell, DMS
  (dux-shell, dux-greeter, dux-search), matugen, cava, foot, iio-niri, satty,
  input-remapper, cardwire, tuned (also provides the power-profiles-daemon
  API via tuned-ppd), xdg-terminal-exec(-nautilus), the fonts.
- **Ghostty** (from projectbluefin/dakota, built with Zig) is the default
  terminal: it heads `/usr/share/xdg-terminal-exec/xdg-terminals.list`, which
  niri's Mod+T, Nautilus and DMS go through. New users get DMS's own Ghostty
  config (`theme = dankcolors`, themed by matugen). foot stays as a fallback.
- **Kept from GNOME OS:** Nautilus, GNOME Disks, the portals, NetworkManager
  (+ VPN plugins), firewalld, fprintd, flatpak, cups, fwupd, all codecs and
  GStreamer plugin packs.
- **Left out on purpose:**
  - GNOME Software, Text Editor, Loupe, Papers and Baobab (install them as
    Flatpaks).
  - GNOME's Flatpak platform (`sdk-platform.bst`: Yelp, gjs/mozjs).
  - The ibus input-method engines, fish and words.
  - Homebrew and CLI tools (fastfetch, fzf, gum, chezmoi, ...). Homebrew
    installs to `/home`, so it can be set up after installation.

## Building

```sh
just generate-keys      # or: make -C overlay/gnome-build-meta/files/boot-keys IMPORT_MODE=snakeoil (testing only)
just iso                # out/iso/disk.iso
just update-images      # out/update-images/ (sysupdate folder)
```

## The CachyOS kernel

`elements/fdms/kernel/linux-cachyos.bst` builds the pre-patched source tree
that CachyOS publishes for each release
(`github.com/CachyOS/linux/releases`, e.g. `cachyos-7.3.8-1`). It follows the
layout of freedesktop-sdk's `components/linux.bst`, so module signing, the
UKI, `kernel-devel` and the NVIDIA build work unchanged. The config is built
up in this order:

1. `files/fdms/kernel/config-cachyos`: CachyOS's `linux-cachyos/config`.
2. `cachyos-config.sh`: the options the PKGBUILD's `prepare()` applies, fixed
   to the default scheduler (EEVDF, as CachyOS ships it), Clang ThinLTO, x86-64-v3 (`GENERIC_CPU` + `X86_64_VERSION=3`),
   1000 Hz, full tickless, full preemption, -O3, THP always.
3. `fdsdk-config.sh` + `config-utils.sh`: copied from the freedesktop-sdk
   junction (MIT). Everything GNOME OS relies on, including module signing
   against `/keys/linux-module-cert.crt` (modules are signed afterwards in
   `gnomeos/initramfs/signed-modules.bst`, lockdown comes from the command
   line). The build fails if any option it expects is missing.
4. `fdms-config.sh`: no module compression (the signing step compresses),
   `DEFAULT_HOSTNAME="(none)"` instead of `cachyos`, and
   `CONFIG_LSM="landlock,lockdown,yama,integrity,apparmor,bpf"`. AppArmor must
   come before BPF, or auditd cannot enable auditing. Don't use
   freedesktop-sdk's list here: CachyOS builds LoadPin in enforcing mode, and
   that list would turn it on and block module loading from `/usr`.

The kernel is built with `LLVM=1`, so `gnomeos-deps/nvidia-drivers.bst`
builds NVIDIA kernel-open with LLVM too. Its driver version is independent of
the kernel again.

**Bumping:** `utils/bump-cachyos.py` (daily in CI) follows linux-cachyos'
PKGBUILD: the release tarball, pkgrel, `config-cachyos` and the NVIDIA
driver CachyOS pairs with that kernel (in patch 0004). `cachyos-config.sh` is
not generated; when `prepare()` changed, the pull request shows the diff to
port by hand. The gnome-build-meta update refreshes `fdsdk-config.sh` and
`config-utils.sh` from freedesktop-sdk.

## Initramfs differences

`files/gnomeos/generate-initramfs/modules/50-kmod/module.sh`:
- **Adds** `drivers/block`, `cdrom`, `ata`, `virtio`, `usb/{host,storage}`, `char/tpm`,
  `crypto`, `fs/{isofs,fat,nls}`. The freedesktop-sdk kernel builds these in;
  the CachyOS config ships many of them as modules. Without `loop.ko`, the
  live ISO cannot find `/usr`.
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

## Extensions on the ISO (snapd, AppArmor, NVIDIA)

GNOME OS ships these only through sysupdate. The freedesktop-dms ISO carries
them so they work from the first boot:

- **Fourth ISO partition `fdms-extensions`** (erofs,
  `files/secure-repart-config/iso/30-extensions.conf`). It holds the snapd
  sysext and confext and the `nvidia-modules`/`nvidia-runtime` sysexts. It
  sits outside the ESP, so the 240 MB ESP limit for DVD booting still holds.
- **AppArmor:** the live UKI keeps `apparmor.addon.efi`. The AppArmor parser
  and `apparmor.service` come with the snapd sysext.
- **NVIDIA:** `gnomeos-generator` looks for an NVIDIA display controller
  (PCI vendor `0x10de`, class `0x03`) in the live session. If it finds one,
  it blacklists nouveau before udev coldplug and creates
  `/run/gnomeos/nvidia-gpu`.
- **Live session:** `fdms-live-extensions.service` mounts the partition and
  links the images into `/run/extensions` and `/run/confexts` (NVIDIA only
  when detected). It then refreshes sysext/confext, loads `nvidia_drm` and
  starts AppArmor/snapd.
- **Installer:** copies the images to the target's `/var/lib/extensions` and
  `/var/lib/confexts` under the names sysupdate uses. It also puts
  `apparmor.addon.efi` (and, with NVIDIA, `nvidia.addon.efi` plus
  `nvidia-modules.raw`) into the target UKI's `extra.d`, and enables the
  `snapd`, `apparmor` (and `nvidia-driver`) features in
  `/etc/sysupdate.d/*.feature.d/`. It then re-points the live merge at the
  installed copies so the USB stick can be removed.

## Optional extensions

These are published with every update but only installed when their
sysupdate feature is enabled:

| Feature | Contents | Elements |
|---|---|---|
| `coolercontrol` | CoolerControl daemon (`coolercontrold.service`, web UI on http://localhost:11987) | `gnomeos/coolercontrol/` (patch 0008), contents in `elements/fdms/sysext/coolercontrol.bst` |
| `sunshine` | Sunshine game streaming host (user unit `app-dev.lizardbyte.app.Sunshine.service`, web UI on https://localhost:47990) | `gnomeos/sunshine/` (patch 0009), contents in `elements/fdms/sysext/sunshine.bst` |

Enable one with `sudo updatectl enable coolercontrol --now`. That is the
same as writing `[Feature]` `Enabled=true` to
`/etc/sysupdate.d/coolercontrol.feature.d/enable.conf` and running
`sudo updatectl update`. The extension's service starts at the next boot,
or right away with `sudo systemctl start coolercontrold`.
Sunshine opens network ports, so it does not start on its own: enable it
per user with
`systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service`.

Sunshine is built entirely from source (`elements/fdms/sysext/sunshine/`):

- `ffmpeg.bst`: LizardByte's build-deps superbuild at the commit Sunshine
  pins. It builds the static FFmpeg, libcbs, x264, x265 and SVT-AV1 that
  Sunshine otherwise downloads prebuilt. Its patch is in
  `patches/sunshine-build-deps/`.
- `cuda.bst`: nvcc and the static CUDA runtime, from NVIDIA's
  per-component redistributable archives. Build-only.
- The web UI's npm packages are `remote` sources, loaded into npm's cache
  before `npm ci --offline`.
- `utils/bump-sunshine.py [tag]` moves all of it to a Sunshine release
  (default: the newest stable one): the submodule refs, the npm sources
  (`utils/generate-sunshine-npm-sources.py`) and `ffmpeg.bst` (build-deps at
  the commit Sunshine pins, its submodules and CPM packages).

To add another extension, copy `gnomeos/coolercontrol/` in patch 0008. Its
contents come from a stub stack in `gnomeos-deps/` that `elements/gnome-build-meta.bst`
overrides with an element under `elements/fdms/sysext/`.

Not included yet: liquidctl (AIO coolers handled by CoolerControl's liqctld
helper).

## Default niri / DMS config

Zirconium's dotfiles, [zirconium-dev/zdots](https://github.com/zirconium-dev/zdots)
(Apache-2.0), fetched at a pinned commit by `elements/fdms/niri-defaults.bst`
(update it with `just bst source track fdms/niri-defaults.bst`). Our changes
are two patches in `patches/zdots/`: paths instead of chezmoi templates, and
no binds for programs we do not ship. The Ghostty config and the copy script
are in `files/fdms/niri-defaults/`. Installed:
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

## Artifact cache

Built artifacts are shared through a private Buildbarn cache
(`utils/cache-server/`, client certificates only). CI runs on a self-hosted
runner (label `fdms`) on the same machine as the cache and reaches it at
`localhost` through the `FDMS_CACHE_CLIENT` secret. `just bst` uses a cache
when `~/.config/fdms-cache/client-local.crt` exists
(`utils/buildstream-cache.conf`). Each CI run builds only the dependencies
the cache does not have yet.

## Keeping up to date

`.github/workflows/update.yml` keeps every pinned source current, in groups.
Each group updates its pins on a fresh `update/<group>` branch, one commit
per change, opens (or refreshes) a pull request and starts `build.yml` on
that branch. Branch builds never publish. Every build boots the new ISO in
QEMU first (`.github/scripts/boot-test.py`: it waits for the live user's
niri session); nothing is merged or published unless that passes. For the
low-risk groups, a build that succeeds merges the branch into `main` (rebasing it if `main` moved)
and starts the build of `main` that publishes; the others wait for review,
and merging them publishes as usual. A group whose scripts left notes for a
person (in the pull request) is never merged automatically.

| Group | When | What | Merged |
|---|---|---|---|
| `kernel` | daily | `utils/bump-cachyos.py`: CachyOS kernel, its config, the NVIDIA driver | automatically, unless the NVIDIA driver or `prepare()` changed |
| `elements` | Mondays | `bst source track` of the elements under `elements/fdms/` (except the ones below), including their Cargo, Go and submodule pins | automatically |
| `gnome-build-meta` | Mondays | `.github/scripts/update-gnome-build-meta.sh`: the junction, the patches, freedesktop-sdk, BuildStream plugins, the bst2 image | by hand |
| `sunshine` | Mondays | `utils/bump-sunshine.py` (stable releases only), and its libraries | automatically |
| `releases` | Mondays | `utils/bump-release.py`: CoolerControl, Maple Mono, Ghostty (with its Zig dependencies and Zig, `utils/generate-ghostty-sources.py`) | automatically |
| `cuda` | monthly | `utils/bump-release.py cuda`: the newest CUDA 13.x | automatically |
| `zirconium` | monthly | `.github/scripts/report-upstreams.sh`: an issue listing what zirconium-hawaii and dakota changed in elements we ported from them | (report only) |

Run a group by hand from the Actions tab (`update`, "Run workflow"), or
locally with `.github/scripts/update.sh <group>` (with `bst` on `PATH`).
Dependabot updates the Actions the workflows use. The update jobs run on
GitHub's runners without secrets; they need "Allow GitHub Actions to create
and approve pull requests" in the repository's Actions settings.

## Updates

The `.transfer` files use `@sysupdate-url@`, filled from `sysupdate-url`
(patch 0002): the public Oracle Cloud Object Storage bucket `fdms`.
`.github/workflows/build.yml` builds the update images on every push to
`main`, signs `SHA256SUMS` with the distribution key and uploads them,
keeping the newest two versions (`.github/scripts/publish-sysupdate.sh`).
Keys: `utils/export-ci-keys.sh` generates them (RSA-4096 for UEFI/shim,
P-384 for everything else) and packs them for the `FDMS_BOOT_KEYS` secret.

Storage layout: `/home` is a btrfs subvolume (systemd's `Q /home`) and the
root is mounted with `compress=zstd:1` (patch 0007). `/etc` cannot be its
own subvolume: systemd-confext puts the overlay workdir next to the upper
dir and overlayfs needs both on one filesystem.

## Known gaps / TODO

- Not yet verified on hardware: TPM unlock and NVIDIA on this kernel.
- The installer keeps its GNOME icon and internal `org.gnome.Installer` names.
- `deps-devel.bst` (devel sysext) still pulls the GNOME developer tools.
- The installer is not yet tested end to end (install, reboot, TPM unlock).
- x86_64 only, and the kernel needs an x86-64-v3 CPU (Haswell / Zen 1 or
  newer).
