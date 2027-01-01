# freedesktop-dms

freedesktop-dms is a Linux desktop distribution built on
[GNOME OS](https://gitlab.gnome.org/GNOME/gnome-build-meta). It keeps GNOME
OS's image-based design—an immutable EROFS `/usr` verified by dm-verity, A/B
`systemd-sysupdate`, signed UKIs and sysexts—and changes the desktop and
kernel:

| GNOME OS | freedesktop-dms |
|---|---|
| GNOME Shell + GDM | [niri](https://github.com/niri-wm/niri) + DankMaterialShell (packaged as `dux-shell`), greetd + `dms-greeter` |
| freedesktop-sdk kernel | the CachyOS kernel, built from source with Clang ThinLTO and x86-64-v3 settings |

**To install it, see [INSTALL.md](INSTALL.md).** It covers the ISO download,
writing the USB stick, disk encryption, and turning Secure Boot back on with
our keys. The short version: you need UEFI, an x86-64-v3 CPU (Intel Haswell /
AMD Zen 1 or newer), and an 8 GB or larger USB stick. A TPM 2.0 is recommended
for automatic disk encryption and unlock. Without a TPM 2.0, the root disk is
not encrypted.

## The desktop

The live ISO starts a temporary niri session and opens the installer. On an
installed system, greetd and the DMS greeter handle login.

- **Terminal:** Ghostty is the default, with foot as a fallback. The default
  niri configuration uses Ghostty through `xdg-terminal-exec`.
- **Files:** Dux Files opens folders and is the default file manager. Nautilus
  stays installed for the open and save dialogs provided by the desktop
  portals.
- **Apps and development:** Flatpak is included for desktop apps; Toolbox or
  Distrobox can be used for development tools. GNOME Software, Text Editor,
  Loupe, Papers and Baobab are intentionally left out—install them as Flatpaks
  if you want them.
- **Personal configuration:** new accounts get defaults based on Zirconium's
  [zdots](https://github.com/zirconium-dev/zdots). System-wide niri rules live
  in `/usr/share/fdms/niri/fdms.kdl`; personal overrides belong in
  `~/.config/niri/local.kdl`. Updates can change the shared rules without
  rewriting existing home directories.

The image also includes Xwayland support and GameMode. Optional `sched_ext`
schedulers are installed but none runs by default; start one with
`scxctl start -s scx_lavd` (or another supported scheduler). The CachyOS kernel
uses EEVDF with CachyOS's tweaks by default.

## System updates

Use the updater in DMS or run `fdms-update` in a terminal, then reboot to start
the new version. You do not need to download another ISO.

GNOME OS keeps `/usr` in a read-only EROFS image verified by dm-verity. With
A/B slots, `systemd-sysupdate` can write the next image to the inactive slot
while you keep using the current one. Your files and local configuration live
outside the immutable image.

The [updater](files/fdms/update/internal/update/run.go) tries to reconstruct
the next image from the installed one and download only missing chunks. If it
cannot reconstruct a file, it falls back to a full download. For systems
installed from the published ISO, updates come from the project's
nightly `systemd-sysupdate` server. A system installed from a locally signed ISO
trusts updates signed by your own keys instead.

## Optional extensions

System extensions add software to the read-only system and update with it.
Enable the features you want, then reboot or start the relevant service as
described below.

| Feature | Command |
|---|---|
| CoolerControl fan control | `sudo updatectl enable coolercontrol --now` |
| Sunshine game streaming host | `sudo updatectl enable sunshine --now` |

CoolerControl starts at boot; its web interface is at
<http://localhost:11987>. To start it immediately, run
`sudo systemctl start coolercontrold`. Sunshine opens network ports, so enable
its user service explicitly:

```sh
systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service
```

AppArmor and extra codecs are enabled by default and arrive through sysupdate.
The ISO also carries the NVIDIA driver extensions; when an NVIDIA GPU is
detected, the live session and installer use them. Snap support is opt-in:
`sudo updatectl enable snapd`, then `sudo updatectl update`. GNOME OS's `devel`
and `debug` extensions are not offered—use Toolbox or Distrobox for development
instead.

## How the repository is put together

This is not a fork of GNOME OS. gnome-build-meta, zirconium-hawaii and dakota
are BuildStream *junctions*: other projects pinned to a commit, whose build
recipes can be used, patched or overridden locally.

| Junction or path | What it provides |
|---|---|
| [gnome-build-meta](elements/gnome-build-meta.bst) (`gnome-51`) | GNOME OS image construction, boot chain, installer and update layout |
| [zirconium-hawaii](elements/zirconium.bst) | niri, DMS, the greeter and most desktop components |
| [dakota](elements/dakota.bst) | Ghostty and the Zig toolchain used to build it |
| `elements/fdms/` and `files/fdms/` | The kernel integration, session glue, updater, branding and optional extensions |
| `patches/` | One patch per change to gnome-build-meta, zirconium, dakota, Sunshine or its build dependencies |
| `overlay/gnome-build-meta/` | Signing keys (gitignored) and the image version written by CI |

All three junctions share the same freedesktop-sdk. The GNOME junction replaces
the GNOME Shell and app selections and overrides the SDK kernel with our CachyOS
recipe. The [kernel recipe](elements/fdms/kernel/linux-cachyos.bst) applies
CachyOS's configuration, freedesktop-sdk's module-signing and UKI requirements,
and our own kernel settings in that order. The NVIDIA open kernel modules are
built with LLVM against the matching kernel. See
[the kernel bump script](utils/bump-cachyos.py) for the release updates.

## Building locally

You need [just](https://just.systems/) and Podman, with permission to run
privileged containers and access `/dev/fuse`. The [Justfile](Justfile) runs
BuildStream in a privileged container with host networking, in the same container
version CI uses; generating keys also needs GNU Make, OpenSSL and GnuPG. Run
these commands from the repository root:

```sh
just generate-keys      # once; reuse the same keys in other checkouts
just iso                # writes out/iso/disk.iso
just update-images      # writes out/update-images/
```

Generate the keys once and reuse the same key set in other checkouts. Back up
the keys if you want to keep updating a system installed from your local ISO.
If you import existing keys instead, run `utils/gnome-51-keys.sh` once afterward
for the names expected by gnome-51.

The optional private [shared artifact cache](utils/cache-server/README.md) is
used when you have a client certificate in `~/.config/fdms-cache/`; `just bst`
can push to it as well as pull from it. Builds continue without it when it is
unreachable.

## Testing in a VM

For an interactive session, use UEFI with Secure Boot off and a CPU model that
exposes x86-64-v3. niri can fall back to software rendering in a VM, although
accelerated graphics will be faster.

The same automated boot check used by CI can be run locally:

```sh
.github/scripts/boot-test.py out/iso/disk.iso --out out/boot-test
```

It needs Python 3, QEMU, OVMF and access to `/dev/kvm`. Set `OVMF_CODE` and
`OVMF_VARS` if your firmware paths differ from the
[script's defaults](.github/scripts/boot-test.py). The script writes a report
and serial log to `out/boot-test/` and powers off the VM. For install-and-reboot
tests, the script also accepts `--disk`, `--tpm` (which needs `swtpm`) and
`--vars`; see [tests.yml](.github/workflows/tests.yml) for the `--check` command
CI uses.

## Keeping up to date

A push to `main` that changes what the OS is built from starts
[.github/workflows/build.yml](.github/workflows/build.yml); documentation-only
changes do not. The workflow builds the update images and ISO, boots the ISO in
QEMU, and—on `main`—publishes signed system updates and an ISO candidate after
the boot test passes.

The candidate is not the public download yet. Every Sunday,
[.github/workflows/tests.yml](.github/workflows/tests.yml) installs the latest
candidate in QEMU with a software TPM, boots the installed system, checks the
account and greeter, and only then publishes the ISO at the address in
[INSTALL.md](INSTALL.md). The same workflow runs the Python and Go unit tests
on relevant pull requests and pushes to `main`, as well as scheduled and manual
runs.

[.github/workflows/update.yml](.github/workflows/update.yml) keeps pinned
sources current: upstreams and the kernel are tracked daily, gnome-build-meta,
elements, Sunshine and CoolerControl on Mondays, and CUDA monthly. Each group
uses an update branch and pull request. Currently, groups auto-merge after a
successful build and boot test unless the update script leaves notes for a
person or a patch no longer applies.

### Patches

When a gnome-build-meta patch no longer applies, the update job opens an issue
naming it. In a gnome-build-meta checkout at the new commit, with `$FDMS` set to
this repository's path:

```sh
git am --3way "$FDMS"/patches/gnome-build-meta/*.patch
# fix the conflict, git add the files, then: git am --continue
rm "$FDMS"/patches/gnome-build-meta/*.patch
git format-patch --zero-commit --no-signature --numbered \
  -o "$FDMS"/patches/gnome-build-meta <new commit>..HEAD
```

Commit the result here, and the next update run will pick it up.

## Known limitations

- Only x86_64 is supported, and the kernel needs an x86-64-v3 CPU.
- CI's end-to-end install test runs in QEMU with a software TPM. Physical TPM
  unlock, Secure Boot enrollment and NVIDIA hardware are not covered by that
  test. [INSTALL.md](INSTALL.md) covers TPM and Secure Boot setup and recovery.
- The installer still has GNOME's icon and internal `org.gnome.Installer`
  names.
- CoolerControl does not yet include `liquidctl` support.

## License

[MIT](LICENSE), as in gnome-build-meta. The software in the images has its own
licenses.
