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
    podman run --rm $([ -t 0 ] && echo -it) \
        --privileged \
        --device /dev/fuse \
        --network=host \
        --pids-limit -1 \
        -v "{{base_dir}}":/pwd \
        -v "$HOME/.config/buildstream.conf:/root/.config/buildstream.conf" \
        -v "$HOME/.cache/buildstream:/root/.cache/buildstream:rw" \
        -w /pwd \
        "{{bst_image}}" bst --colors {{ARGS}}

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
