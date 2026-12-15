#!/bin/bash
# Set up (or update) the BuildStream artifact cache on this machine: the
# Buildbarn containers as podman quadlets, their configuration, and the PKI.
# See README.md. Run as root; safe to run again: keys and certificates that
# exist are kept, the configuration and quadlets are updated, the services
# restarted.
#
#     sudo utils/cache-server/setup.sh
#
# Prints, at the end, the value for the FDMS_CACHE_CLIENT repository secret.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
B=/var/lib/fdms-cache

apt-get install -y -qq podman openssl >/dev/null

mkdir -p "$B/config" "$B/pki" "$B"/storage/{cas-chunks,cas-chunk-mappings,ac}/persistent_state
install -m0644 "$here"/common.libsonnet "$here"/storage.jsonnet "$here"/remote-asset.jsonnet "$B/config/"
install -m0644 "$here"/bb-storage.container "$here"/bb-remote-asset.container /etc/containers/systemd/

# PKI (P-384). The server certificate covers the names clients use: localhost
# for the CI runner on this machine and for SSH tunnels, plus this host's
# name and addresses.
cd "$B/pki"
key() { openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -subj "/CN=$2" -keyout "$1.key" -out "$1.csr" 2>/dev/null; }
sign() { openssl x509 -req -in "$1.csr" -CA ca.crt -CAkey ca.key -CAcreateserial -days 825 -sha384 -extfile "$2" -out "$1.crt" 2>/dev/null; rm -f "$1.csr"; }
if [ ! -f ca.key ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -days 3650 -sha384 \
        -subj "/CN=freedesktop-dms cache CA" -keyout ca.key -out ca.crt 2>/dev/null
    echo "created the cache CA"
fi
if [ ! -f server.crt ]; then
    san="DNS:localhost,IP:127.0.0.1,DNS:$(hostname)"
    for ip in $(hostname -I); do
        case "${ip}" in *:*) ;; *) san="${san},IP:${ip}" ;; esac
    done
    printf 'subjectAltName=%s\nextendedKeyUsage=serverAuth\n' "${san}" > server.ext
    key server "freedesktop-dms cache"
    sign server server.ext
    echo "created the server certificate (${san})"
fi
printf 'extendedKeyUsage=clientAuth\n' > client.ext
for c in ci local; do
    if [ ! -f "client-$c.crt" ]; then
        key "client-$c" "fdms-cache-$c"
        sign "client-$c" client.ext
        echo "created client certificate client-$c"
    fi
done
chmod 600 ./*.key

systemctl daemon-reload
systemctl restart bb-storage bb-remote-asset
sleep 3
systemctl is-active bb-storage bb-remote-asset

# The CI client's key goes to a root-only file, not the terminal
umask 077
tar -C "$B/pki" -cJf - ca.crt client-ci.crt client-ci.key | base64 -w0 > "$B/pki/FDMS_CACHE_CLIENT.b64"
cat <<EOF

The cache listens on ports 11001 (storage) and 11002 (index), TLS with
client certificates.
- FDMS_CACHE_CLIENT repository secret (CI): the contents of
  $B/pki/FDMS_CACHE_CLIENT.b64
  e.g. sudo cat $B/pki/FDMS_CACHE_CLIENT.b64 | gh secret set FDMS_CACHE_CLIENT -R <owner>/<repo>
- Local builds: copy ca.crt, client-local.crt and client-local.key from
  $B/pki to ~/.config/fdms-cache/ (see README.md, "Clients").
EOF
