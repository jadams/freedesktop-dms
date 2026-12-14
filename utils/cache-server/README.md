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
reaches it at `localhost`. Its 150 GB block file evicts the oldest blocks
when full.

## Versions

Since bb-storage `ca3d8b4` (2026-11-02), the CAS is content-defined-chunking
(CDC) based. Clients still use plain REv2, and the server does the chunking.
That needs `chunkingParameters` on the chunk store's `local` backend.
Without them every upload fails with `This backend only supports storage
backends with RepMaxCDC support`. Keep bb-remote-asset on a version built
against a bb-storage with the same configuration schema (see its `go.mod`).

## Setup (Ubuntu)

```sh
sudo apt install podman openssl
B=/var/lib/fdms-cache
sudo mkdir -p $B/config $B/pki $B/storage/{cas-chunks,cas-chunk-mappings,ac}/persistent_state
sudo cp common.libsonnet storage.jsonnet remote-asset.jsonnet $B/config/
sudo cp bb-storage.container bb-remote-asset.container /etc/containers/systemd/
```

Then create the PKI below and run
`sudo systemctl daemon-reload && sudo systemctl start bb-storage bb-remote-asset`.
The first start allocates the 150 GB block file, which is sparse. Clients on
other machines reach the cache through an SSH tunnel (see "Clients"), so
ports 11001 and 11002 need not be opened to the network.

## PKI

The CA is kept on the server (`/var/lib/fdms-cache/pki/ca.key`).

```sh
cd /var/lib/fdms-cache/pki
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -days 3650 -sha384 \
  -subj "/CN=freedesktop-dms cache CA" -keyout ca.key -out ca.crt
# server certificate: the subjectAltName must cover the names clients use,
# localhost for CI on the same machine and for SSH tunnels
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -subj "/CN=freedesktop-dms cache" \
  -keyout server.key -out server.csr
printf "subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n" > server.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 825 -sha384 \
  -extfile server.ext -out server.crt
# one client certificate per client (ci, local, ...)
c=ci
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -subj "/CN=fdms-cache-$c" \
  -keyout client-$c.key -out client-$c.csr
printf "extendedKeyUsage=clientAuth\n" > client.ext
openssl x509 -req -in client-$c.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 825 -sha384 \
  -extfile client.ext -out client-$c.crt
chmod 600 *.key
```

There is no revocation list. To revoke every client certificate, replace the
CA and issue new client certificates. The server and client certificates
expire after 825 days.

## Clients

- **CI:** the `FDMS_CACHE_CLIENT` secret holds `ca.crt`, `client-ci.crt` and
  `client-ci.key`, created with
  `tar -C ~/.config/fdms-cache -cJf - ca.crt client-ci.crt client-ci.key | base64 -w0`.
  `build.yml` connects to `localhost`, or to the repository variable
  `FDMS_CACHE_HOST` when set.
- **Local:** put `ca.crt`, `client-local.crt` and `client-local.key` in
  `~/.config/fdms-cache/`, and the SSH destination of the cache machine in
  `~/.config/fdms-cache/ssh-target` (ssh arguments, e.g.
  `-J jumphost user@cache-host`). `just cache-tunnel` forwards ports 11001 and
  11002 to localhost; while it runs, `just bst` pulls from the cache and
  pushes to it (`utils/buildstream-cache.conf`).
