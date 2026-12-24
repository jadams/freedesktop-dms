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
#
# Works on Debian/Ubuntu (apt-get) and Oracle Linux/Fedora/RHEL (dnf), x86-64
# or arm64. FDMS_CACHE_GIB sets the size of the chunk store (default 150;
# kept from the first run, see README.md):
#
#     sudo FDMS_CACHE_GIB=130 utils/cache-server/setup.sh
#
# FDMS_CACHE_NAMES adds names (DNS names or IP addresses, comma-separated) to
# the server certificate, for clients that connect directly rather than
# through an SSH tunnel; with it, a running firewalld gets ports 11001 and
# 11002 opened:
#
#     sudo FDMS_CACHE_NAMES=cache.example.org utils/cache-server/setup.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
B=/var/lib/fdms-cache

if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq podman openssl >/dev/null
elif command -v dnf >/dev/null; then
    dnf install -y -q podman openssl >/dev/null
else
    echo "neither apt-get nor dnf found: install podman and openssl, then run this again" >&2
    exit 1
fi

mkdir -p "$B/config" "$B/pki" "$B/sock" "$B"/storage/{cas-chunks,cas-chunk-mappings,ac}/persistent_state
install -m0644 "$here"/common.libsonnet "$here"/storage.jsonnet "$here"/remote-asset.jsonnet "$B/config/"
mkdir -p /etc/containers/systemd
install -m0644 "$here"/bb-storage.container "$here"/bb-remote-asset.container /etc/containers/systemd/

# The chunk store's size. It is kept from the first run: the block file is
# laid out for it, so a different size means starting with an empty cache.
site="$B/config/site.libsonnet"
current=$(sed -n 's/.*casGiB: *\([0-9]*\).*/\1/p' "${site}" 2>/dev/null || true)
# (a cache set up before the size was configurable is 150 GiB)
[ -z "${current}" ] && [ -e "$B/storage/cas-chunks/blocks" ] && current=150
size=${FDMS_CACHE_GIB:-${current:-150}}
case "${size}" in ''|*[!0-9]*) echo "FDMS_CACHE_GIB must be a number of GiB" >&2; exit 1 ;; esac
if [ -n "${current}" ] && [ "${size}" != "${current}" ] && [ -e "$B/storage/cas-chunks/blocks" ]; then
    echo "The chunk store is ${current} GiB. To make it ${size} GiB, empty the cache first:" >&2
    echo "    systemctl stop bb-remote-asset bb-storage && rm -rf $B/storage" >&2
    echo "then run this again with FDMS_CACHE_GIB=${size}." >&2
    exit 1
fi
printf '{ casGiB: %d }\n' "${size}" > "${site}"

# PKI (P-384). The server certificate covers the names clients use: localhost
# for the CI runner on this machine and for SSH tunnels, plus this host's
# name and addresses. Create private keys 0600 from the start; only the public
# certificates are opened to 0644 for the unprivileged containers below.
umask 077
cd "$B/pki"
key() { openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -subj "/CN=$2" -keyout "$1.key" -out "$1.csr" 2>/dev/null; }
sign() { openssl x509 -req -in "$1.csr" -CA ca.crt -CAkey ca.key -CAcreateserial -days 825 -sha384 -extfile "$2" -out "$1.crt" 2>/dev/null; rm -f "$1.csr"; }
if [ ! -f ca.key ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -days 3650 -sha384 \
        -subj "/CN=freedesktop-dms cache CA" -keyout ca.key -out ca.crt 2>/dev/null
    echo "created the cache CA"
fi
san="DNS:localhost,IP:127.0.0.1,DNS:$(hostname)"
for ip in $(hostname -I); do
    case "${ip}" in *:*) ;; *) san="${san},IP:${ip}" ;; esac
done
IFS=, read -ra extra <<< "${FDMS_CACHE_NAMES:-}"
for n in "${extra[@]}"; do
    n=${n// /}
    [ -n "${n}" ] || continue
    if [[ "${n}" =~ ^[0-9.]+$ || "${n}" == *:* ]]; then n="IP:${n}"; else n="DNS:${n}"; fi
    case ",${san}," in *",${n},"*) ;; *) san="${san},${n}" ;; esac
done
# Names from earlier runs are kept (addresses can change)
if [ -f server.ext ] && [ -f server.crt ]; then
    for n in $(sed -n 's/^subjectAltName=//p' server.ext | tr , ' '); do
        case ",${san}," in *",${n},"*) ;; *) san="${san},${n}" ;; esac
    done
fi
printf 'subjectAltName=%s\nextendedKeyUsage=serverAuth\n' "${san}" > server.ext.new
if [ ! -f server.crt ] || ! cmp -s server.ext server.ext.new; then
    mv server.ext.new server.ext
    [ -f server.key ] || key server "freedesktop-dms cache"
    [ -f server.csr ] || openssl req -new -key server.key -subj "/CN=freedesktop-dms cache" -out server.csr 2>/dev/null
    sign server server.ext
    echo "issued the server certificate (${san})"
else
    rm -f server.ext.new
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
chmod 644 ./*.crt

# The containers run as an unprivileged host UID and GID (UIDMap= in the
# quadlets, next to the sysupdate server's). It owns the chunk store and may
# read the server's key; the CA's and the clients' keys stay root's. Only it
# may enter sock/, where bb-storage listens for bb-remote-asset unauthenticated.
ns=2000065536
chown -R "${ns}:${ns}" "$B/storage" "$B/sock"
chmod 700 "$B/sock"
chown "${ns}:${ns}" server.key

if [ -n "${FDMS_CACHE_NAMES:-}" ] && systemctl is-active -q firewalld 2>/dev/null; then
    firewall-cmd -q --permanent --add-port=11001-11002/tcp
    firewall-cmd -q --reload
    echo "firewalld: opened 11001-11002/tcp"
fi

systemctl daemon-reload
systemctl restart bb-storage bb-remote-asset
sleep 3
systemctl is-active bb-storage bb-remote-asset

# The CI client's key goes to a root-only file (umask is 077), not the terminal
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
