# freedesktop-dms helper recipes (bst2 runs inside the freedesktop-sdk bst2 container)
default:
    @just --list

base_dir := env("BUILD_BASE_DIR", ".")
# the same image as CI (kept current by the gnome-build-meta update)
bst_image := env("BST_IMAGE", `cat .github/bst2-image`)

# Run any bst command, e.g. `just bst build gnome-build-meta.bst:gnomeos/live-image.bst`
bst *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p "$HOME/.cache/buildstream"
    touch "$HOME/.config/buildstream.conf"
    # Shared artifact cache (utils/cache-server/README.md): used when the
    # client certificate is in ~/.config/fdms-cache and `just cache-tunnel`
    # is running
    cache=()
    if [ -f "$HOME/.config/fdms-cache/client-local.crt" ]; then
        if (echo >/dev/tcp/127.0.0.1/11001) 2>/dev/null; then
            cache=(-v "$HOME/.config/fdms-cache:/root/.config/fdms-cache:ro"
                   -v "$PWD/utils/buildstream-cache.conf:/root/.config/buildstream-cache.conf:ro")
        else
            echo "Shared cache not reachable (start \`just cache-tunnel\`); building without it" >&2
        fi
    fi
    podman run --rm $([ -t 0 ] && echo -it) \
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
        {{ARGS}}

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
