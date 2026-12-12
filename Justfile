# freedesktop-dms helper recipes (bst2 runs inside the freedesktop-sdk bst2 container)
default:
    @just --list

base_dir := env("BUILD_BASE_DIR", ".")
bst_image := env("BST_IMAGE", "registry.gitlab.com/freedesktop-sdk/infrastructure/freedesktop-sdk-docker-images/bst2:2f09ebe57e18593af0b7a9085230757850f06a9b")

# Run any bst command, e.g. `just bst build gnome-build-meta.bst:gnomeos/live-image.bst`
bst *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p "$HOME/.cache/buildstream"
    touch "$HOME/.config/buildstream.conf"
    # Shared artifact cache (utils/cache-server/README.md): used when the
    # client certificate is in ~/.config/fdms-cache
    cache=()
    if [ -f "$HOME/.config/fdms-cache/client-local.crt" ]; then
        cache=(-v "$HOME/.config/fdms-cache:/root/.config/fdms-cache:ro"
               -v "$PWD/utils/buildstream-cache.conf:/root/.config/buildstream-cache.conf:ro")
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

# Build the live/installer ISO
iso:
    just bst build gnome-build-meta.bst:gnomeos/live-image.bst
    just bst artifact checkout gnome-build-meta.bst:gnomeos/live-image.bst --directory out/iso

# Build the sysupdate folder (usr image, boot entries, sysexts)
update-images:
    just bst build gnome-build-meta.bst:gnomeos/update-images.bst
    just bst artifact checkout gnome-build-meta.bst:gnomeos/update-images.bst --directory out/update-images
