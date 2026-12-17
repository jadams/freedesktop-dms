# BuildStream artifact cache

CI and local builds share BuildStream artifacts through a small
[Buildbarn](https://github.com/buildbarn) server:

- `bb-storage` is the CAS. It listens on port **11001** (TLS), which BuildStream
  uses as its `storage` remote.
- `bb-remote-asset` is the artifact and source index. It listens on port
  **11002** (TLS), which BuildStream uses as its `index` remote. Asset
  references go to bb-storage's action cache.

Every client needs a TLS client certificate signed by the cache's own CA
(P-384). There is no anonymous access.

The server runs on the same machine as the self-hosted CI runner, so CI
reaches it at `localhost`. Its block file (150 GiB unless set otherwise)
evicts the oldest blocks when full.

## Versions

Since bb-storage `ca3d8b4` (2026-11-02), the CAS is content-defined-chunking
(CDC) based. Clients still use plain REv2, and the server does the chunking.
That needs `chunkingParameters` on the chunk store's `local` backend.
Without them every upload fails with `This backend only supports storage
backends with RepMaxCDC support`. Keep bb-remote-asset on a version built
against a bb-storage with the same configuration schema (see its `go.mod`).

## Setup

`setup.sh` does it (as root; safe to run again), and `utils/ci-vm/setup.sh`
runs it as part of setting up the CI machine:

```sh
sudo utils/cache-server/setup.sh
```

It runs on Debian and Ubuntu (apt-get) and on Oracle Linux, Fedora and RHEL
(dnf), on x86-64 or arm64; the Buildbarn images are published for both. On
SELinux systems the quadlets' volumes are labelled with `:z` (shared, as both
containers mount the same directories). Neither container runs as root: root
in them is UID and GID 2000065536 on the host, which owns the chunk store and
the server's key; the CA's and the clients' keys stay readable by root only.

- The chunk store's size: `FDMS_CACHE_GIB` (default 150), e.g.
  `sudo FDMS_CACHE_GIB=130 utils/cache-server/setup.sh` on a 200 GB disk. It
  is set on the first run and kept in `/var/lib/fdms-cache/config/site.libsonnet`.
  bb-storage lays its blocks out for that size and does not notice a change,
  so the script refuses a different size while the cache has data; to
  resize, stop both services, delete `/var/lib/fdms-cache/storage`, and run
  it again with the new size.

- Configuration in `/var/lib/fdms-cache/config`, the two quadlets in
  `/etc/containers/systemd/`, storage in `/var/lib/fdms-cache/storage`. The
  first start allocates the block file, which is sparse.
- PKI in `/var/lib/fdms-cache/pki` (P-384), each part only created when
  missing: the CA (`ca.key` stays on the server), the server certificate
  (subjectAltName: `localhost`, `127.0.0.1`, the host's name and IPv4
  addresses) and the client certificates `client-ci` and `client-local`.
  Certificates expire after 825 days: delete the expired ones and run the
  script again. There is no revocation list; to revoke every client
  certificate, replace the CA (delete `pki/`) and update the clients.
- The CI client's secret value in `pki/FDMS_CACHE_CLIENT.b64` (root only).

Clients on other machines reach the cache through an SSH tunnel (see
"Clients"), so ports 11001 and 11002 need not be opened to the network.

- Direct access instead: `FDMS_CACHE_NAMES` adds the names clients use (DNS
  names or IP addresses, comma-separated) to the server certificate, e.g.
  `sudo FDMS_CACHE_NAMES=cache.example.org utils/cache-server/setup.sh`, and
  with firewalld running opens ports 11001 and 11002. A cloud firewall is
  separate. Every client still needs a certificate from the cache's CA.

## Clients

- **CI:** the `FDMS_CACHE_CLIENT` secret holds `ca.crt`, `client-ci.crt` and
  `client-ci.key` (`pki/FDMS_CACHE_CLIENT.b64`, written by `setup.sh`).
  `build.yml` connects to `localhost`, or to the repository variable
  `FDMS_CACHE_HOST` when set (a name in the server certificate).
- **Local:** put `ca.crt`, `client-local.crt` and `client-local.key` in
  `~/.config/fdms-cache/`. Then either:
  - direct access: the cache's name (one in the server certificate) in
    `~/.config/fdms-cache/host`, or
  - a tunnel: the SSH destination of the cache machine in
    `~/.config/fdms-cache/ssh-target` (ssh arguments, e.g.
    `-J jumphost user@cache-host`); `just cache-tunnel` forwards ports 11001
    and 11002 to localhost.

  When the cache is reachable, `just bst` pulls from it and pushes to it
  (`utils/buildstream-cache.conf`).
