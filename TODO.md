# TODO (from the repo audit, 2026-12-18)

## Must fix

1. **Upstream Python plugins run in CI while the signing keys are on disk**
   (`.github/scripts/update.sh` upstreams case, `build.yml` "Signing keys")
   - zirconium-hawaii and dakota both declare `origin: local` BuildStream
     plugins (zirconium: `plugins/patch_queue.py`, `remote_patch.py`; dakota:
     `chunkah-ownership`). bst loads them into its own process, outside the
     build sandbox, in a container that mounts the whole workspace with
     `--network=host`, and by then the keys are unpacked in
     `overlay/.../boot-keys`.
   - update.yml bumps both to their `testing` branch daily and starts
     build.yml on the branch before any review, and `upstreams` auto-merges.
     One malicious commit to a plugin could take the Secure Boot DB key, the
     module key and the update-signing GPG key.
   - Updates must stay fully automatic, so no review gate (one would stop
     zirconium about 2-3 times a month).
   - Fix: no bst element reads `private-key/` (the GPG home that signs
     `SHA256SUMS`); only publish-sysupdate.sh does. In "Signing keys",
     unpack with `--exclude=private-key`. In "Publish sysupdate images"
     (main only, after bst and the boot test), unpack just `private-key/`
     from FDMS_BOOT_KEYS. Cleanup shreds it as now. Upstream plugin code can
     then never reach the update-signing key.
   - Still exposed: the keys bst stages for signing (PK/KEK/DB, MODULES,
     SYSEXT, PCR). Auto-merge still lets upstream ship code; this only
     makes sure a compromise ends when it is reverted, instead of leaving a
     stolen update key working on every installed machine.

## Should fix

2. **The update service's tests never run** (`elements/fdms/delta.bst`)
   - `delta_test.go` (570 lines) is not run by the element or by CI.
   - Fix: add `- go test ./...` after `go build` in build-commands. Check
     that the httptest server works on loopback in the bst sandbox.

3. **The seed index cache only grows** (`rebuild.go` seeds,
   `delta.go:pruneVersions`)
   - `/var/cache/fdms-delta/seeds/` is never pruned: about 2.3 MB per `/usr`
     version, which adds up to roughly 1 GB a year per machine with daily
     updates.
   - Fix: at the end of `Prepare`, delete the seed files whose key is not an
     installed copy's (`a.Copies[].Key`). Add a stale-seed check to
     `TestPrepare`.

4. **Nothing ties `seekable-zstd.py` to `readSeekTable`**
   - The Go test uses its own Go copy of the writer. If the Python format
     drifts, every client silently falls back to full downloads.
   - Fix: commit a small `.zst`/`.caibx` pair made by `seekable-zstd.py` as
     testdata, and add a test that `readSeekTable` accepts it.

## Nice to have

5. **The on-demand frame fetch ignores cancel** (`frames.go` `GetChunk`)
   - It uses `context.Background()`, so with 3 tries × 5 min a cancel can
     hang for up to 15 min. Fix: store the rebuild ctx in `frameStore` and
     use it.

6. **Unused `FDMS_DELTA_*` env vars** (`delta.go` `NewDelta`)
   - No test or script sets them. Remove them (about -8 lines) unless they
     are used by hand.

Smaller items left out: the unbounded `fetch` read before the signature
check, the window between the `SHA256SUMS` and `.gpg` uploads, and a tiny
client race in `fdms-updated` right after polkit approves a call.

Not checked: `patches/`, most elements, the kernel config scripts,
`boot-test.py`, `bst-progress.py`, `bump-sunshine.py`,
`generate-sunshine-npm-sources.py`, `utils/cache-server`, `utils/ci-vm`.
`go test` was not run (Go is not installed locally).
