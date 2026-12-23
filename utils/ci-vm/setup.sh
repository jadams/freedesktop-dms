#!/bin/bash
# Set up the CI machine: a self-hosted GitHub Actions runner for build.yml
# plus the BuildStream artifact cache (utils/cache-server). See README.md in
# this directory. Run as root on Ubuntu (26.04), from a checkout of this
# repository; safe to run again.
#
#     sudo utils/ci-vm/setup.sh [--token REGISTRATION_TOKEN] [--repo OWNER/REPO]
#                               [--name NAME] [--swap SIZE]
#
# --token is needed the first time (and to re-register): a runner
# registration token, e.g. from
#     gh api -X POST repos/OWNER/REPO/actions/runners/registration-token --jq .token
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)

repo=jadams/freedesktop-dms
name=$(hostname)
token=""
swap=16G
while [ $# -gt 0 ]; do
    case "$1" in
        --token) token=$2; shift 2 ;;
        --repo) repo=$2; shift 2 ;;
        --name) name=$2; shift 2 ;;
        --swap) swap=$2; shift 2 ;;
        *) echo "unknown option $1" >&2; exit 1 ;;
    esac
done

user=runner
home=/home/${user}
dir=${home}/actions-runner

echo "== packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# podman (rootless bst), acl (/dev/kvm), qemu + ovmf (boot test), swtpm
# (install test), awscli + gnupg (publishing), the rest for the workflow's shell steps
apt-get install -y -qq podman uidmap fuse-overlayfs acl qemu-system-x86 ovmf \
    swtpm swtpm-tools awscli gnupg zstd python3 xz-utils git jq curl ca-certificates >/dev/null

echo "== swap (${swap}): big C++/Rust links spike memory"
if ! swapon --show=NAME --noheadings | grep -qx /swapfile; then
    [ -f /swapfile ] || { fallocate -l "${swap}" /swapfile; chmod 600 /swapfile; mkswap -q /swapfile; }
    swapon /swapfile
    grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "== the ${user} user: no sudo, no extra groups"
if ! id "${user}" >/dev/null 2>&1; then
    useradd --create-home --shell /bin/bash --comment "GitHub Actions runner" "${user}"
fi
# rootless podman: subordinate ids, and a user manager without a login
grep -q "^${user}:" /etc/subuid || usermod --add-subuids 165536-231071 --add-subgids 165536-231071 "${user}"
loginctl enable-linger "${user}"
uid=$(id -u "${user}")

echo "== /dev/kvm for the boot test"
echo "KERNEL==\"kvm\", RUN+=\"/usr/bin/setfacl -m u:${user}:rw /dev/kvm\"" > /etc/udev/rules.d/90-runner-kvm.rules
setfacl -m "u:${user}:rw" /dev/kvm

echo "== artifact cache"
"${here}/../cache-server/setup.sh"

echo "== GitHub Actions runner"
if [ ! -x "${dir}/config.sh" ]; then
    release=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest)
    version=$(jq -r .tag_name <<<"${release}" | sed 's/^v//')
    sha=$(jq -r .body <<<"${release}" | sed -n 's/.*<!-- BEGIN SHA linux-x64 -->\([0-9a-f]\{64\}\)<!-- END SHA linux-x64 -->.*/\1/p')
    tarball=actions-runner-linux-x64-${version}.tar.gz
    curl -fsSL -o "/tmp/${tarball}" "https://github.com/actions/runner/releases/download/v${version}/${tarball}"
    echo "${sha}  /tmp/${tarball}" | sha256sum -c --quiet
    install -d -o "${user}" -g "${user}" "${dir}"
    runuser -u "${user}" -- tar -C "${dir}" -xzf "/tmp/${tarball}"
    rm "/tmp/${tarball}"
    "${dir}/bin/installdependencies.sh" >/dev/null
    echo "installed runner ${version}"
fi
if [ ! -f "${dir}/.runner" ] || [ -n "${token}" ]; then
    [ -n "${token}" ] || { echo "the runner is not registered: pass --token" >&2; exit 1; }
    if [ -f "${dir}/.runner" ]; then
        # config.sh refuses a configured runner, and --replace only replaces
        # the registration on GitHub: drop the old service and configuration
        [ ! -f "${dir}/.service" ] || (cd "${dir}" && ./svc.sh stop && ./svc.sh uninstall) >/dev/null
        rm -f "${dir}"/{.runner,.credentials,.credentials_rsaparams,.service}
    fi
    (cd "${dir}" && runuser -u "${user}" -- ./config.sh --unattended --replace \
        --url "https://github.com/${repo}" --token "${token}" --name "${name}" --labels fdms)
fi
# The job environment: rootless podman needs the user's runtime directory
(cd "${dir}" && runuser -u "${user}" -- ./env.sh >/dev/null)
grep -q '^XDG_RUNTIME_DIR=' "${dir}/.env" || echo "XDG_RUNTIME_DIR=/run/user/${uid}" >> "${dir}/.env"
svc=$(cd "${dir}" && cat .service 2>/dev/null || true)
if [ -z "${svc}" ] || ! systemctl cat "${svc}" >/dev/null 2>&1; then
    (cd "${dir}" && ./svc.sh install "${user}" >/dev/null)
    svc=$(cat "${dir}/.service")
fi
systemctl restart "${svc}"
sleep 3
systemctl show -p User,ActiveState "${svc}"

cat <<EOF

Done. In the repository's settings (see utils/ci-vm/README.md):
- secret FDMS_CACHE_CLIENT: /var/lib/fdms-cache/pki/FDMS_CACHE_CLIENT.b64
- secrets FDMS_BOOT_KEYS, UPDATES_S3_ACCESS_KEY, UPDATES_S3_SECRET_KEY,
  OCI_S3_ACCESS_KEY, OCI_S3_SECRET_KEY (the ISO)
EOF
