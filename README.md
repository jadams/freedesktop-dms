# freedesktop-dms

GNOME OS ([gnome-build-meta](https://gitlab.gnome.org/GNOME/gnome-build-meta))
with its image-based design kept: immutable erofs `/usr` with dm-verity, A/B
`systemd-sysupdate`, signed UKIs and sysexts. It changes two things:

| GNOME OS | freedesktop-dms |
|---|---|
| GNOME Shell + GDM | [niri](https://github.com/YaLTeR/niri) + DankMaterialShell (packaged as `dux-shell`), greetd + `dms-greeter` |
| freedesktop-sdk kernel | the **CachyOS kernel built from source** (`linux-cachyos`: EEVDF + CachyOS tweaks, Clang ThinLTO, x86-64-v3) |

**To install it, see [INSTALL.md](INSTALL.md)**: download the ISO, write it to
a USB stick, install, and optionally turn Secure Boot back on with our keys.

Everything else in the boot chain is GNOME OS's: a signed UKI with signed
PCR policies, modules signed with our own key, NVIDIA kernel-open built
from the `.run`, and the apparmor/nvidia/live UKI addons.

The desktop is not packaged here: it comes from
[zirconium-hawaii](https://github.com/zirconium-dev/zirconium-hawaii) (niri,
DMS and their stack) and [dakota](https://github.com/projectbluefin/dakota)
(Ghostty), which build on the same gnome-build-meta branch and are used
through BuildStream junctions. They package and test those elements; this
repository picks them, and an update job follows both daily. What is ours is
the kernel integration, the session glue and a few patches.

## Layout

This repository is not a fork: gnome-build-meta (its `gnome-51` branch),
zirconium and dakota are BuildStream junctions, and every difference from
them is in one of these places.

| What | Where |
|---|---|
| Changes to GNOME OS, one patch per change | `patches/gnome-build-meta/*.patch` |
| GNOME OS elements replaced by ours | `overrides:` in `elements/gnome-build-meta.bst` (our packages, the optional extensions' contents, the branding, and in its freedesktop-sdk the kernel) |
| Files laid over gnome-build-meta that are not patches | `overlay/gnome-build-meta/`: the signing keys and their tooling (`files/boot-keys`, keys gitignored) and `include/image-version.yml` (written by CI) |
| The desktop, from zirconium and dakota | `elements/zirconium.bst`, `elements/dakota.bst` (their gnome-build-meta and freedesktop-sdk junctions are replaced by ours), picked in `elements/fdms/desktop.bst` |
| Changes to zirconium and dakota | `patches/zirconium/*.patch`, `patches/dakota/*.patch` |
| Everything we add | `elements/fdms/`, `files/fdms/` |

- `elements/freedesktop-sdk.bst` and `freedesktop-sdk-extra.bst` are links
  to gnome-build-meta's junctions, so everything uses the one
  freedesktop-sdk gnome-build-meta builds with. `elements/gnome-build-meta.bst`
  overrides its `components/linux.bst` with `fdms/kernel/linux-cachyos.bst`
  (the CachyOS kernel, `files/fdms/kernel/`).
- The image's package list is gnome-build-meta's `gnomeos-deps/deps.bst`,
  changed by patch 0014: GNOME Shell and the apps out, the freedesktop-sdk
  platform instead of GNOME's, and our own packages (`fdms/deps.bst`: the
  desktop, `fdms/desktop.bst`) through a placeholder the junction overrides.
- `patches/zirconium/`: patches to zirconium, applied to its junction like
  gnome-build-meta's. niri may use a software renderer in VMs (set by
  `files/fdms/session/60-fdms-niri-vm.sh`), and stops sending frame
  callbacks while monitors are off (a backport from niri main). Our niri
  patches go in `patches/niri-fdms/` inside zirconium, apart from
  zirconium's own `patches/niri/`. DMS (zirconium's `dux-shell.bst`) gets a
  systemd-sysupdate backend for its updater, so it shows OS updates and
  installs them with `fdms-update`. A zirconium update they no longer apply
  to fails to build, and waits for them to be rebased by hand.
- `elements/fdms/session.bst`, `files/fdms/`: greetd/greeter PAM and config
  (`/etc/pam.d/fdms-login`: oo7 instead of zirconium's gnome-keyring, with
  oo7-daemon started for niri sessions, and `fdms-keyring-prompter` for the
  keyring's password dialogs, which GNOME Shell shows on GNOME), the live
  session.
- `elements/fdms/sysext/`, `elements/fdms/kernel/`: the optional extensions
  and the kernel, which nobody else packages.
- `utils/gnome-51-keys.sh`: gnome-51 reads some signing keys under older
  names than our keys have (they were made with master's tooling) and trusts
  sysext signatures through the kernel keyring; it makes those files from
  our keys. CI runs it; run it once locally after importing keys.
- Inside gnome-build-meta, element and file names stay `gnomeos*` to keep
  the patches small.

### Updating gnome-build-meta

`.github/scripts/update-gnome-build-meta.sh` does it weekly (see "Keeping
up to date"): the junction ref (the newest commit of the branch it tracks,
`gnome-51`), the patches refreshed against the new base (freedesktop-sdk
moves with it), and the bst2 image of CI (`.github/bst2-image`). Two things
stay manual:

- **The next GNOME release.** Change the junction's `track:` (e.g. to
  `gnome-52`) once zirconium and dakota have moved, and rebase the patches
  as below. If the new branch uses master's key names
  (`legacy-tpm2-pcr-*`, `system-tpm2-pcr-*`) and enrolls the sysext key at
  boot, drop `utils/gnome-51-keys.sh` and its step in `build.yml`.

- **A patch that no longer applies.** The script opens an issue naming it.
  Rebase it in a gnome-build-meta checkout at the new commit
  (`git am --3way patches/gnome-build-meta/*.patch`, fix, `git am
  --continue`, then `git format-patch --zero-commit --no-signature --numbered
  -o patches/gnome-build-meta <new commit>..HEAD`) and commit it; the next run
  takes the update.

## Package set

The desktop matches zirconium's core/desktop set (see
`zirconium-hawaii/SOFTWARE.md`):
- **From zirconium** (`zirconium.bst:`): niri, xwayland-satellite, dux-qt-runtime, DMS
  (dux-shell, dux-greeter, dux-search), matugen, cava, foot, iio-niri, satty,
  input-remapper, cardwire, tuned (also provides the power-profiles-daemon
  API via tuned-ppd), xdg-terminal-exec(-nautilus), the fonts.
- **Ghostty** (`dakota.bst:bluefin/ghostty.bst`, built with Zig) is the default
  terminal: it heads `/usr/share/xdg-terminal-exec/xdg-terminals.list`, which
  niri's Mod+T, Nautilus and DMS go through. New users get DMS's own Ghostty
  config (`theme = dankcolors`, themed by matugen). foot stays as a fallback.
- **Performance / gaming:** the sched_ext schedulers and scx_loader (from
  zirconium) for the CachyOS kernel's sched_ext. None runs by default: start
  one with `scxctl start -s scx_lavd` (or `scx_bpfland`, ...), or set
  `default_sched` in `/etc/scx_loader.toml` to start it at boot. GameMode's
  daemon, which Flatpak games and launchers reach through its portal.
- **Dux Files** (`elements/fdms/dux-files.bst`, `dfiles`) is the default file
  manager (folders, niri's Mod+E). Nautilus stays for the open and save
  dialogs, which xdg-desktop-portal-gnome gets from it.
- **libfuse 2** (`elements/fdms/fuse2.bst`, the library only) for AppImages
  made with the old type 2 runtime. GNOME OS has only fuse3; libfuse 2 mounts
  through fuse3's `fusermount3`.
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
just generate-keys      # once: our own keys (gitignored; CI imports them from a secret)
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

1. `config-cachyos`: CachyOS's `linux-cachyos/config`, downloaded (pinned by
   sha256) at the linux-cachyos commit the kernel follows.
2. `cachyos-config.sh`: the options the PKGBUILD's `prepare()` applies, fixed
   to the default scheduler (EEVDF, as CachyOS ships it), Clang ThinLTO, x86-64-v3 (`GENERIC_CPU` + `X86_64_VERSION=3`),
   1000 Hz, full tickless, full preemption, -O3, THP always.
3. `fdsdk-config.sh` + `config-utils.sh`: freedesktop-sdk's (MIT), downloaded
   at the commit of our freedesktop-sdk junction. Everything GNOME OS relies on, including module signing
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
builds NVIDIA kernel-open with LLVM too. The recipe is gnome-build-meta's; the
driver version is the one CachyOS builds with its kernel (`_nv_ver`), set in
`patches/gnome-build-meta/0004-*`, so kernel and driver always match.
gnome-build-meta's own version is downloaded too, but not used.

**Bumping:** `utils/bump-cachyos.py` (daily in CI) follows linux-cachyos'
PKGBUILD: the release tarball, pkgrel, the `config-cachyos` download and the
NVIDIA driver version.
`cachyos-config.sh` is not generated; when `prepare()` changed, the pull
request shows the diff to port by hand. The gnome-build-meta update moves the
`fdsdk-config.sh` and `config-utils.sh` downloads with freedesktop-sdk. Only
`cachyos-config.sh` and `fdms-config.sh` are kept in this repository.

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

Everything specific to the live session is set up by one systemd
generator, `fdms-live-generator`, and only on the live boot
(`root=live:gnomeos`); on installed systems it creates nothing, so they have
no live units and run greetd as packaged, with the dms-greeter. On the live
boot it creates `fdms-live.service`, which runs before greetd:

- `fdms-live-extensions` (see below; not in safe mode, and a failure does not
  stop the live session)
- `fdms-live-setup`: a passwordless `live` user (uid 900, in
  `wheel`) that exists only in `/run`, like the account GNOME OS's live
  session makes in gnome-initial-setup: a JSON user record in `/run/userdb`
  (read through nss-systemd) and a home on a tmpfs at `/run/live-home`,
  started from `/etc/skel`.

and a greetd drop-in with the live config
(`/usr/share/fdms/greetd-live.toml`), which logs that user straight into
`niri-session`.

The installer UI opens through niri's own autostart: `fdms-live-setup` gives
the live user a `~/.config/niri/local.kdl` with `spawn-at-startup` for it
(niri does not run GNOME OS's XDG autostart file). It is also listed in the
DMS launcher.

The installer asks for the first user account (full name, username,
password). GNOME OS leaves this to gnome-initial-setup. The daemon method
`InstallWithUser` creates the account in `wheel` once the live root has
been moved to the target disk; it is the first regular account (uid 1000).
The live user is not on that root, so the installed system never has it.

## Extensions on the ISO (NVIDIA) and by default (AppArmor)

GNOME OS ships its extensions only through sysupdate. The freedesktop-dms ISO
also carries the NVIDIA driver, so the live session and a fresh install work
on NVIDIA GPUs before any update:

- **Fourth ISO partition `fdms-extensions`** (erofs,
  `files/secure-repart-config/iso/30-extensions.conf`) with the
  `nvidia-modules`/`nvidia-runtime` sysexts, outside the ESP (the 240 MB ESP
  limit for DVD booting still holds); the `nvidia.addon.efi` UKI addon is kept
  in the ISO's ESP.
- **Detection:** `gnomeos-generator` looks for an NVIDIA display controller
  (PCI vendor `0x10de`, class `0x03`) in the live session. If it finds one,
  it blacklists nouveau before udev coldplug and creates
  `/run/gnomeos/nvidia-gpu`.
- **Live session:** `fdms-live-extensions` (in `fdms-live.service`) mounts the
  partition and, with an NVIDIA GPU, links the images into `/run/extensions`,
  refreshes sysext and loads `nvidia_drm`.
- **Installer:** with an NVIDIA GPU, copies the images to the target's
  `/var/lib/extensions` under the names sysupdate uses, puts
  `nvidia.addon.efi` and `nvidia-modules.raw` into the target UKI's
  `extra.d`, and enables the `nvidia-driver` feature. It then re-points the
  live merge at the installed copies so the USB stick can be removed.

AppArmor (`apparmor.addon.efi`) is not on the ISO and not used in the live
session. Like `codecs-extra`, its sysupdate feature is enabled by default
(patch 0005), so an installed system downloads it with its first update.
snapd (with its confext) is opt-in, as in GNOME OS: `sudo updatectl enable
snapd`, then update.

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

GNOME OS's `devel` extension (the GNOME SDK and GNOME's developer tools,
for building GNOME on GNOME OS) and `debug` extension (debug info) are not
built or offered (patch 0011): develop in toolbox or distrobox containers,
which the image includes.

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
no binds for programs we do not ship. Installed:
- `/usr/share/fdms/niri/fdms.kdl`: system binds, layout, input and window
  rules.
- `/etc/skel/`: `~/.config/niri/config.kdl` (includes the system file, DMS's
  `dms/*.kdl` and an optional `local.kdl`), DMS settings, GTK/Qt/foot colours,
  and DMS's default Ghostty config.

`useradd --create-home` copies `/etc/skel` into new homes: the account the
installer creates and the live session's user. Existing homes are never
touched, unlike zirconium's chezmoi setup. (On GNOME OS `/etc/skel` comes
from the image's base confext, so it is current after every update.)

## Testing in a VM

niri normally refuses software (llvmpipe) rendering.
A niri patch (in `patches/zirconium/`) adds an opt-in, and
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
(`utils/cache-server/`, client certificates only) on the server at
`fdms.o.bit.sc`. CI runs on GitHub's runners (`ubuntu-24.04`) and reaches the
cache there through the `FDMS_CACHE_CLIENT` secret. Each CI run builds only
the dependencies the cache does not have yet; GitHub's runners keep nothing
between runs, so the cache is what makes a run short.

The kernel is also cached a compiler call at a time, with recc (project option
`recc`, `upload-local-build` in CI): CI keeps each call's result in the same
server's action cache, so a kernel update recompiles only the files that
changed. The ThinLTO link is not cached. A rebuild with every file unchanged
took 18 minutes instead of 36.

A self-hosted runner works too (`utils/ci-vm/`, label `fdms`, with the cache
on the same machine): set the repository variables `FDMS_RUNNER=fdms` and
`FDMS_CACHE_HOST=localhost`. It runs as its own unprivileged user, `runner`
(no sudo, no docker or lxd group), and builds in rootless podman. Its build
cache is `~runner/.cache/buildstream`; for the boot test it has `/dev/kvm`
through an ACL (`/etc/udev/rules.d/90-runner-kvm.rules`).

Local builds share it with the client certificate in `~/.config/fdms-cache/`
(`utils/cache-server/README.md`, "Clients"), either directly, with the cache's
name in `~/.config/fdms-cache/host`, or through an SSH tunnel: the SSH
destination in `~/.config/fdms-cache/ssh-target` (e.g. `-J jumphost
user@cache-host`) and `just cache-tunnel` running. `just bst` then uses the
cache (`utils/buildstream-cache.conf`), and builds without it when it is not
reachable.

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
| `upstreams` | daily | the zirconium and dakota junctions to their newest commit | automatically |
| `kernel` | daily | `utils/bump-cachyos.py`: CachyOS kernel and its config | automatically, unless `prepare()` changed |
| `elements` | Mondays | `bst source track` of our own elements under `elements/fdms/` (the zirconium dotfiles and shared files, DMS's Ghostty config; except the ones below) | automatically |
| `gnome-build-meta` | Mondays | `.github/scripts/update-gnome-build-meta.sh`: the junction (along `gnome-51`), the patches, freedesktop-sdk, the bst2 image | automatically (a patch that no longer applies, including the package set's, opens an issue instead) |
| `sunshine` | Mondays | `utils/bump-sunshine.py` (stable releases only), and its libraries | automatically |
| `releases` | Mondays | `utils/bump-release.py`: CoolerControl | automatically |
| `cuda` | monthly | `utils/bump-release.py cuda`: the newest CUDA 13.x | automatically |

Run a group by hand from the Actions tab (`update`, "Run workflow"), or
locally with `.github/scripts/update.sh <group>` (with `bst` on `PATH`).
Dependabot updates the Actions the workflows use, in one pull request a
month. Merge it yourself: it changes workflow files, which the update jobs
may not push. Nothing tests it beforehand, but the build of `main` that the
merge starts uses the new Actions and fails before publishing if one broke.
Old Action versions stop working eventually (GitHub retires the Node.js
versions they run on, with warnings in the build logs first), so do not let
them pile up for long. The update jobs run on
GitHub's runners without secrets; they need "Allow GitHub Actions to create
and approve pull requests" in the repository's Actions settings.

## Updates

The `.transfer` files use `@sysupdate-url@`, filled from `sysupdate-url`
(patch 0002): our sysupdate server, `https://fdms.o.bit.sc/nightly/sysupdate/`
(`utils/sysupdate-server/`). `.github/workflows/build.yml` builds the update
images on every push to `main`, signs `SHA256SUMS` with the distribution key
and uploads them,
keeping the newest two versions (`.github/scripts/publish-sysupdate.sh`).
Keys: `utils/export-ci-keys.sh` generates them (RSA-4096 for UEFI/shim,
P-384 for everything else) and packs them for the `FDMS_BOOT_KEYS` secret.

Storage layout: `/home` is a btrfs subvolume (systemd's `Q /home`) and the
root is mounted with `compress=zstd:1` (patch 0007). `/etc` cannot be its
own subvolume: systemd-confext puts the overlay workdir next to the upper
dir and overlayfs needs both on one filesystem.

The encrypted root uses 4096-byte LUKS sectors and dm-crypt's
`no_read_workqueue`/`no_write_workqueue` flags, stored in the LUKS2 header
(patch 0013); together with AES-NI built into the kernel this keeps small I/O
on NVMe fast. Installs from before patch 0013 can set the flags once with
`sudo cryptsetup refresh root --perf-no_read_workqueue
--perf-no_write_workqueue --allow-discards --persistent` (it asks for the
passphrase or recovery key); `sudo cryptsetup status root` lists them under
`flags:`. Their 512-byte sectors stay unless the volume is re-encrypted.

## Known gaps / TODO

- Not yet verified on hardware: TPM unlock and NVIDIA on this kernel.
- The installer keeps its GNOME icon and internal `org.gnome.Installer` names.
- The installer is not yet tested end to end (install, reboot, TPM unlock).
- x86_64 only, and the kernel needs an x86-64-v3 CPU (Haswell / Zen 1 or
  newer).
