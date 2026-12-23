# freedesktop-dms helper recipes (bst2 runs inside the freedesktop-sdk bst2 container)
default:
    @just --list

base_dir := env("BUILD_BASE_DIR", ".")
# the same image as CI (kept current by the gnome-build-meta update)
bst_image := env("BST_IMAGE", `cat .github/bst2-image`)

# Run any bst command, e.g. `just bst build gnome-build-meta.bst:gnomeos/live-image.bst`
[positional-arguments]
bst *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p "$HOME/.cache/buildstream" "$HOME/.config"
    touch "$HOME/.config/buildstream.conf"
    # Shared artifact cache (utils/cache-server/README.md): used when the
    # client certificate is in ~/.config/fdms-cache, at the address in
    # ~/.config/fdms-cache/host, or through `just cache-tunnel` without one
    cache=()
    if [ -f "$HOME/.config/fdms-cache/client-local.crt" ]; then
        host=localhost
        [ -s "$HOME/.config/fdms-cache/host" ] && host=$(tr -d ' \n' < "$HOME/.config/fdms-cache/host")
        if timeout 5 bash -c "echo >/dev/tcp/${host}/11001" 2>/dev/null; then
            conf="$HOME/.config/fdms-cache/buildstream-cache.conf"
            sed "s|https://localhost:|https://${host}:|" utils/buildstream-cache.conf > "${conf}"
            cache=(-v "$HOME/.config/fdms-cache:/root/.config/fdms-cache:ro"
                   -v "${conf}:/root/.config/buildstream-cache.conf:ro")
        elif [ "${host}" = localhost ]; then
            echo "Shared cache not reachable (start \`just cache-tunnel\`); building without it" >&2
        else
            echo "Shared cache at ${host} not reachable; building without it" >&2
        fi
    fi
    # a terminal only when output goes to one too: piped output stays as it is
    tty=()
    [ -t 0 ] && tty+=(-i)
    [ -t 0 ] && [ -t 1 ] && tty+=(-t)
    podman run --rm "${tty[@]}" \
        --privileged \
        --device /dev/fuse \
        --network=host \
        --pids-limit -1 \
        -v "{{base_dir}}":/pwd \
        -v "$HOME/.config/buildstream.conf:/root/.config/buildstream.conf" \
        -v "$HOME/.cache/buildstream:/root/.cache/buildstream:rw" \
        "${cache[@]}" \
        -w /pwd \
        "{{bst_image}}" bst --colors \
        $([ ${#cache[@]} -gt 0 ] && echo --config /root/.config/buildstream-cache.conf) \
        "$@"

# Generate a fresh set of secure boot / module / sysext keys (never commit the .key files)
generate-keys:
    make -C overlay/gnome-build-meta/files/boot-keys
    utils/gnome-51-keys.sh >/dev/null

# The SSH destination and options are in ~/.config/fdms-cache/ssh-target,
# e.g. "-J jumphost user@cache-host".
# Forward the shared artifact cache to localhost:11001/11002 (leave it running)
cache-tunnel:
    ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:11001:localhost:11001 -L 127.0.0.1:11002:localhost:11002 $(cat "$HOME/.config/fdms-cache/ssh-target")

# Build the live/installer ISO
iso:
    just bst build gnome-build-meta.bst:gnomeos/live-image.bst
    just bst artifact checkout gnome-build-meta.bst:gnomeos/live-image.bst --directory out/iso

# Build the sysupdate folder (usr image, boot entries, sysexts)
update-images:
    just bst build gnome-build-meta.bst:gnomeos/update-images.bst
    just bst artifact checkout gnome-build-meta.bst:gnomeos/update-images.bst --directory out/update-images
