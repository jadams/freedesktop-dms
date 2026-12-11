#!/usr/bin/env bash
# Bump the prebuilt CachyOS EAC kernel + nvidia-open in lockstep.
#
# Reads the cachyos-v3 repo database, prints the current versions and rewrites
# the url/ref pairs in the kernel elements. The NVIDIA userspace in
# elements/gnomeos-deps/nvidia-drivers.bst must match the nvidia-utils version
# printed here; this script updates it when the .run is reachable.
set -euo pipefail

repo="${CACHYOS_REPO:-https://mirror.cachyos.org/repo/x86_64_v3/cachyos-v3}"
db="${repo##*/}.db"
top="$(git rev-parse --show-toplevel)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

curl -sSfL -o "${tmp}/${db}" "${repo}/${db}"
mkdir "${tmp}/db"
tar -xf "${tmp}/${db}" -C "${tmp}/db"

field() { # pkg field
  local d
  d="$(find "${tmp}/db" -maxdepth 1 -type d -regex ".*/$1-[0-9][^/]*" | head -n1)"
  [ -n "${d}" ] || { echo "package $1 not found in ${db}" >&2; exit 1; }
  awk -v f="%$2%" '$0==f{getline; print; exit}' "${d}/desc"
}

update() { # element pkg
  local file sha
  file="$(field "$2" FILENAME)"
  sha="$(field "$2" SHA256SUM)"
  echo "$2: ${file} ${sha}"
  python3 - "${top}/$1" "$2" "${file}" "${sha}" <<'PY'
import re, sys
path, pkg, fname, sha = sys.argv[1:]
s = open(path).read()
pat = re.compile(r'(url: cachyos:)' + re.escape(pkg) + r'-[0-9][^\n]*\.pkg\.tar\.zst\n(\s*ref: )[0-9a-f]{64}')
s, n = pat.subn(lambda m: m.group(1) + fname + '\n' + m.group(2) + sha, s)
assert n == 1, f"{pkg}: expected one source in {path}, found {n}"
open(path, 'w').write(s)
PY
}

update elements/fdms/kernel/linux-cachyos-eac.bst linux-cachyos-eac
update elements/fdms/kernel/linux-cachyos-eac.bst linux-cachyos-eac-headers
update elements/fdms/kernel/linux-cachyos-eac-nvidia-open.bst linux-cachyos-eac-nvidia-open

kver="$(field linux-cachyos-eac VERSION)-cachyos-eac"
sed -i "s/^  kernel-version: .*/  kernel-version: ${kver}/" \
  "${top}/elements/fdms/kernel/linux-cachyos-eac.bst" \
  "${top}/elements/fdms/kernel/linux-cachyos-eac-nvidia-open.bst"

nv="$(field nvidia-utils VERSION)"; nv="${nv%-*}"
echo "nvidia-utils: ${nv}"
cur="$(grep -oP 'Linux-x86_64/\K[0-9.]+(?=/)' "${top}/elements/gnomeos-deps/nvidia-drivers.bst")"
if [ "${cur}" != "${nv}" ]; then
  url="https://us.download.nvidia.com/XFree86/Linux-x86_64/${nv}/NVIDIA-Linux-x86_64-${nv}.run"
  echo "downloading ${url} to hash it..."
  sha="$(curl -sSfL "${url}" | sha256sum | cut -d' ' -f1)"
  sed -i -e "s#${cur}/NVIDIA-Linux-x86_64-${cur}.run#${nv}/NVIDIA-Linux-x86_64-${nv}.run#" \
         -e "/NVIDIA-Linux-x86_64-${nv}.run/{n;s/ref: [0-9a-f]\{64\}/ref: ${sha}/}" \
         "${top}/elements/gnomeos-deps/nvidia-drivers.bst"
fi
echo "kernel ${kver}, nvidia ${nv}: done. Review with git diff."
