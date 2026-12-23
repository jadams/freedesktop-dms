#!/bin/bash
# Set up (or update) the sysupdate server on this machine: versitygw (an S3
# API over plain files) for CI's uploads, and Caddy for HTTPS, as podman
# quadlets. See README.md. Run as root; safe to run again: the S3 keys are
# kept, the configuration and quadlets are updated, the services restarted.
#
#     sudo FDMS_SERVER_NAME=updates.example.org utils/sysupdate-server/setup.sh
#
# FDMS_SERVER_NAME is the name clients and CI use: a DNS name pointing here
# (certificates from Let's Encrypt, which needs ports 80 and 443 reachable),
# or an IP address (certificates from Caddy's own CA, for testing).
# FDMS_S3_BUCKET (default fdms) and FDMS_S3_REGION (default us-ashburn-1,
# what build.yml sends unless S3_REGION is set) are optional.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
B=/var/lib/fdms-sysupdate
name=${FDMS_SERVER_NAME:?set FDMS_SERVER_NAME to the DNS name or IP address of this server}
bucket=${FDMS_S3_BUCKET:-fdms}
region=${FDMS_S3_REGION:-us-ashburn-1}
case "${bucket}" in *[!a-z0-9.-]*|'') echo "FDMS_S3_BUCKET: lowercase letters, digits, . and - only" >&2; exit 1 ;; esac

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

mkdir -p "$B/s3/${bucket}" "$B/caddy"
# The containers run as an unprivileged host UID and GID (UIDMap= in the
# quadlets; far above the ranges useradd gives users, which end at 600100000).
# It owns what they write: the buckets and Caddy's certificates. The
# configuration stays root's, readable.
ns=2000000000
chown -R "${ns}:${ns}" "$B/s3" "$B/caddy"
# So Caddy may bind ports 80 and 443 without root's privileges
echo 'net.ipv4.ip_unprivileged_port_start = 80' > /etc/sysctl.d/50-fdms-sysupdate.conf
sysctl -q -p /etc/sysctl.d/50-fdms-sysupdate.conf
mkdir -p /etc/containers/systemd
install -m0644 "$here"/versitygw.container "$here"/caddy.container /etc/containers/systemd/

# The S3 keys CI uploads with (root only; created once)
umask 077
if [ ! -f "$B/s3.env" ]; then
    printf 'ROOT_ACCESS_KEY_ID=%s\nROOT_SECRET_ACCESS_KEY=%s\n' \
        "$(openssl rand -hex 10 | tr a-f A-F)" "$(openssl rand -base64 30)" > "$B/s3.env"
    echo "created the S3 keys in $B/s3.env"
fi
sed -i '/^VGW_REGION=/d' "$B/s3.env"
echo "VGW_REGION=${region}" >> "$B/s3.env"
umask 022

# An IP address gets a certificate from Caddy's internal CA; a name, from
# Let's Encrypt
tls=
if [[ "${name}" =~ ^[0-9.]+$ || "${name}" == *:* ]]; then
    tls="tls internal"
fi
# IPv6 addresses need brackets in URLs and in the Caddyfile
addr=${name}
[[ "${name}" != *:* || "${name}" == \[*\] ]] || addr="[${name}]"
cat > "$B/Caddyfile" <<EOF
# Written by utils/sysupdate-server/setup.sh
{
	admin off
}

# Downloads: the bucket's files as they are, e.g.
# https://${addr}/nightly/sysupdate/SHA256SUMS
${addr} {
	${tls}
	root * /srv/${bucket}
	# versitygw's uploads in progress
	@private path /.sgwtmp /.sgwtmp/*
	respond @private 404
	file_server
}

# The S3 API (versitygw), for uploads
${addr}:11000 {
	${tls}
	reverse_proxy 127.0.0.1:7070
}
EOF

if systemctl is-active -q firewalld 2>/dev/null; then
    for p in 80/tcp 443/tcp 11000/tcp; do
        firewall-cmd -q --permanent --add-port="${p}"
    done
    firewall-cmd -q --reload
    echo "firewalld: opened 80, 443 and 11000/tcp"
fi

systemctl daemon-reload
systemctl restart versitygw caddy
sleep 3
systemctl is-active versitygw caddy

cat <<EOF

Downloads: https://${addr}/<branch>/sysupdate/ (sysupdate-url).
CI uploads (build.yml): https://${addr}:11000, bucket ${bucket}, region ${region}
(the repository variables UPDATES_S3_ENDPOINT, UPDATES_S3_BUCKET and S3_REGION
if they differ from build.yml's defaults); the secrets UPDATES_S3_ACCESS_KEY
and UPDATES_S3_SECRET_KEY are the two keys in $B/s3.env, e.g.
  sudo sh -c '. $B/s3.env; printf %s "\$ROOT_ACCESS_KEY_ID"' | gh secret set UPDATES_S3_ACCESS_KEY -R <owner>/<repo>
  sudo sh -c '. $B/s3.env; printf %s "\$ROOT_SECRET_ACCESS_KEY"' | gh secret set UPDATES_S3_SECRET_KEY -R <owner>/<repo>
EOF
if [ -n "${tls}" ]; then
    echo "Certificates come from Caddy's own CA (an IP address): clients need"
    echo "$B/caddy/caddy/pki/authorities/local/root.crt"
fi
