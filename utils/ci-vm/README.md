# CI machine

`build.yml` runs on GitHub's runners by default. It can run on one
self-hosted GitHub Actions runner (label `fdms`) instead, on a VM that also
hosts the BuildStream artifact cache (`utils/cache-server/`): set the
repository variables `FDMS_RUNNER=fdms` and `FDMS_CACHE_HOST=localhost`. This
directory sets that machine up from scratch; `setup.sh` is safe to run again
(to update, or to check that nothing drifted).

## The VM

Ubuntu 26.04 with nested virtualization (the boot test runs QEMU/KVM). What
it runs on now, as an LXD VM:

```sh
lxc launch ubuntu:26.04 fdms --vm \
  -c limits.cpu=32 -c limits.memory=32GiB -d root,size=500GiB
lxc config device override fdms eth0 ipv4.address=10.54.181.92   # fixed address
```

32 threads and 32 GB are what the build is sized for (`BST_MEMORY` in
`build.yml`, `max-jobs` in the BuildStream config); the disk holds the build
cache (about 160 GB), the artifact cache (up to 150 GB) and the images.
`/dev/kvm` must exist in the VM (the host's KVM module needs nested
virtualization enabled).

## Setup

As the VM's admin user (with sudo), from a checkout of this repository:

```sh
git clone https://github.com/jadams/freedesktop-dms.git && cd freedesktop-dms
token=$(gh api -X POST repos/jadams/freedesktop-dms/actions/runners/registration-token --jq .token)
sudo utils/ci-vm/setup.sh --token "$token"
```

(Run the `gh api` line wherever `gh` is logged in, and pass the token over;
it is valid for an hour. Without `--token`, an already registered runner is
kept.)

It sets up:

- **Packages**: podman (rootless builds), qemu + OVMF (boot test), awscli and
  gnupg (publishing), acl, and what the workflow's steps use.
- **Swap**: a 16 GB `/swapfile` (`--swap` to change), so a memory spike in a
  big link slows the build down instead of failing it.
- **The `runner` user**: no sudo and no extra groups, with subordinate ids and
  lingering for rootless podman. Jobs run as this user, so nothing a job
  runs is root on the machine.
- **`/dev/kvm`** for `runner`, through an ACL that a udev rule
  (`/etc/udev/rules.d/90-runner-kvm.rules`) reapplies at boot.
- **The artifact cache**: `utils/cache-server/setup.sh` (quadlets, configuration,
  PKI; see its README).
- **The runner**: the newest `actions/runner` release (checksum verified) in
  `~runner/actions-runner`, registered with `--labels fdms`, as a systemd
  service running as `runner`, with `XDG_RUNTIME_DIR` in its job
  environment (`.env`) for podman.

## Repository settings

Secrets (Settings → Secrets and variables → Actions):

| Secret | What |
|---|---|
| `FDMS_CACHE_CLIENT` | the artifact cache's CA and CI client certificate; `setup.sh` writes it to `/var/lib/fdms-cache/pki/FDMS_CACHE_CLIENT.b64` |
| `FDMS_BOOT_KEYS` | the signing keys, from `utils/export-ci-keys.sh` |
| `UPDATES_S3_ACCESS_KEY`, `UPDATES_S3_SECRET_KEY` | the sysupdate server the update images are published to (`utils/sysupdate-server`) |
| `OCI_S3_ACCESS_KEY`, `OCI_S3_SECRET_KEY` | the Oracle Object Storage bucket the installer ISO is published to |

Variables: `FDMS_RUNNER=fdms` and `FDMS_CACHE_HOST=localhost` for this
machine (the defaults are GitHub's runners and `fdms.o.bit.sc`), and
optionally `KEEP_VERSIONS` (default 2).

Under Actions → General, "Allow GitHub Actions to create and approve pull
requests" must be on for the update workflow.
