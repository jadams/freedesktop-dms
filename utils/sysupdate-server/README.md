# Sysupdate server

A self-hosted replacement for the Oracle Object Storage bucket that CI
publishes the sysupdate images to. A bucket's free tier limits its size
(20 GB) and its requests, and delta updates (`fdms-update`) fetch the parts of
an image they lack with a few hundred range requests per client update. A
server of our own has neither limit.

- [versitygw](https://github.com/versity/versitygw) is the S3 API that CI
  uploads with (`.github/scripts/publish-sysupdate.sh`, unchanged). Its POSIX
  backend stores each object as an ordinary file:
  `/var/lib/fdms-sysupdate/s3/<bucket>/<key>`. It listens on localhost only.
- [Caddy](https://caddyserver.com/) does HTTPS:
  - port **443**: the bucket's files, read-only, for clients (sysupdate and
    fdms-update only ever GET files). No directory listings.
  - port **11000**: the S3 API (versitygw), for CI.
  - port **80**: redirects to HTTPS, and answers Let's Encrypt.

Both run as podman quadlets, from images published for x86-64 and arm64.
Neither runs as root: root in their containers is UID and GID 2000000000 on
the host, which owns the buckets and Caddy's state, and setup.sh sets
`net.ipv4.ip_unprivileged_port_start = 80` (in
`/etc/sysctl.d/50-fdms-sysupdate.conf`) so Caddy can bind ports 80 and 443. The
artifact cache (`utils/cache-server/`) can run on the same machine.

## Setup

As root (safe to run again), on Debian/Ubuntu or Oracle Linux/Fedora/RHEL:

```sh
sudo FDMS_SERVER_NAME=updates.example.org utils/sysupdate-server/setup.sh
```

- `FDMS_SERVER_NAME`: the DNS name clients and CI use. Caddy gets its
  certificate from Let's Encrypt, so the name must point at this machine and
  ports 80 and 443 must be reachable. An IP address works too, for testing:
  Caddy then uses its own CA, which clients must trust
  (`/var/lib/fdms-sysupdate/caddy/caddy/pki/authorities/local/root.crt`).
- `FDMS_S3_BUCKET` (default `fdms`) and `FDMS_S3_REGION` (default
  `us-ashburn-1`, the region build.yml signs requests for).
- The S3 keys are created once, in `/var/lib/fdms-sysupdate/s3.env` (root
  only).
- With firewalld running, ports 80, 443 and 11000 are opened. A cloud
  firewall (an Oracle security list, for example) is separate: open them
  there too.

Files: the quadlets in `/etc/containers/systemd/`, everything else in
`/var/lib/fdms-sysupdate/` (`Caddyfile`, `s3.env`, `s3/` for the buckets,
`caddy/` for certificates).

## Switching CI and clients over

Installed systems find updates at the URL built into their image, so they
have to receive an image with the new URL from the old bucket first:

1. **Clients**: change `sysupdate-url` (patch 0002 of gnome-build-meta, in
   its `project.conf`) to `https://<name>/%{sysupdate-branch}/sysupdate/`,
   and let CI publish that image to the Oracle bucket as usual. Install it
   everywhere (until then, an image with the new URL just finds no updates).
2. **CI**: set the repository variables `S3_ENDPOINT=https://<name>:11000`,
   `S3_BUCKET` and `S3_REGION` (as setup.sh prints them), and the secrets
   `OCI_S3_ACCESS_KEY` and `OCI_S3_SECRET_KEY` to the keys in `s3.env`.
   Without the variables, build.yml keeps using the Oracle bucket.

The ISO goes to the same bucket: `https://<name>/<branch>/iso/`.
