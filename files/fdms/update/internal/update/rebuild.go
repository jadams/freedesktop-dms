package update

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"

	"github.com/folbricht/desync"
	"github.com/folbricht/desync/pkg/chunkers"
)

// artifact is one file of the update, rebuilt once for the transfers that
// install it (nvidia-modules goes to two places).
type artifact struct {
	Name       string // as listed, e.g. snapd-x86-64_c.7.raw.zst
	Plain      string // its uncompressed name; the index is Plain.caibx
	Compressed bool   // published as a seekable Plain.zst
	Local      string // the rebuilt file's name, listed in SHA256SUMS
	Transfers  []transfer
	Patterns   []string    // per transfer, the drop-in's MatchPattern
	Copies     []installed // installed copies of any version, the seeds
}

// Prepare rebuilds the files of version that can be, and points their
// transfers at them. It returns how many transfers it pointed; an error
// means none, and sysupdate downloads everything.
func (d *Delta) Prepare(ctx context.Context, version string) (int, error) {
	for _, dir := range []string{"", "v", "seeds"} {
		if err := os.MkdirAll(filepath.Join(d.Cache, dir), 0o755); err != nil {
			return 0, err
		}
	}

	// The signed listing, verified like sysupdate does.
	sumsData, err := fetch(ctx, d.SourceURL+"SHA256SUMS")
	if err != nil {
		return 0, err
	}
	sig, err := fetch(ctx, d.SourceURL+"SHA256SUMS.gpg")
	if err != nil {
		return 0, err
	}
	if err := d.verify(sumsData, sig, d.Keyring); err != nil {
		return 0, fmt.Errorf("SHA256SUMS signature check failed: %w", err)
	}
	sums := parseSums(sumsData)

	artifacts := d.artifacts(sums, version)
	if len(artifacts) == 0 {
		d.pruneVersions("")
		return 0, fmt.Errorf("nothing of %s to rebuild from installed copies", version)
	}
	vdir := filepath.Join(d.Cache, "v", version)
	if err := os.MkdirAll(vdir, 0o755); err != nil {
		return 0, err
	}
	if err := writeListing(vdir, sumsData, sig); err != nil {
		return 0, err
	}

	pointed, rebuilt := 0, 0
	var fromCopies, downloaded uint64
	for _, a := range artifacts {
		if !exists(filepath.Join(vdir, a.Local)) {
			copied, fetched, err := d.rebuild(ctx, sums, vdir, a)
			if err != nil {
				if ctx.Err() != nil {
					return 0, ctx.Err()
				}
				say("No delta for %s: %v", a.Plain, err)
				continue
			}
			rebuilt++
			fromCopies += copied
			downloaded += fetched
		}
		for i, t := range a.Transfers {
			if err := d.writeDropin(t.Name, version, vdir, a.Patterns[i]); err != nil {
				d.Clean(false) // those already written
				return 0, err
			}
			pointed++
		}
	}
	d.pruneVersions(version)
	if pointed == 0 {
		return 0, fmt.Errorf("no file of %s could be rebuilt", version)
	}
	if rebuilt > 0 {
		say("%s is ready to install: %d file(s) rebuilt, %s from installed copies, %s downloaded",
			version, rebuilt, humanBytes(fromCopies), humanBytes(downloaded))
	} else {
		say("%s is ready", version)
	}
	return pointed, nil
}

// artifacts finds the files of version to rebuild: those of an enabled
// transfer that is not at version yet, published with an index, with a copy
// installed by any transfer of the same file.
func (d *Delta) artifacts(sums Sums, version string) []*artifact {
	var out []*artifact
	byName := map[string]*artifact{}
	for _, t := range loadTransfers(d.Root, dropinName) {
		if !t.enabled(d.Root) {
			continue
		}
		name, pattern := t.listed(sums, version)
		if name == "" {
			continue
		}
		copies := d.installedCopies(t)
		if installedAt(copies, version) {
			continue
		}
		plain, compressed := strings.CutSuffix(name, ".zst")
		if _, ok := sums.Hashes[plain+".caibx"]; !ok {
			continue
		}
		local, dropPattern := plain, pattern
		if compressed {
			if _, ok := sums.Hashes[plain+".plain"]; !ok {
				continue
			}
			local, dropPattern = plain+".plain", strings.TrimSuffix(pattern, ".zst")+".plain"
		}
		a := byName[name]
		if a == nil {
			a = &artifact{Name: name, Plain: plain, Compressed: compressed, Local: local}
			byName[name] = a
			out = append(out, a)
		}
		a.Transfers = append(a.Transfers, t)
		a.Patterns = append(a.Patterns, dropPattern)
		a.Copies = append(a.Copies, copies...)
	}
	return slices.DeleteFunc(out, func(a *artifact) bool { return len(a.Copies) == 0 })
}

func installedAt(copies []installed, version string) bool {
	for _, c := range copies {
		if c.Version == version {
			return true
		}
	}
	return false
}

// rebuild assembles a's file in vdir from its installed copies and the
// chunks they lack. It returns the bytes taken from the copies and the
// bytes downloaded.
func (d *Delta) rebuild(ctx context.Context, sums Sums, vdir string, a *artifact) (uint64, uint64, error) {
	// The index, checked against the signed listing.
	index := a.Plain + ".caibx"
	indexData, err := fetch(ctx, d.SourceURL+index)
	if err != nil {
		return 0, 0, err
	}
	if sha256Hex(indexData) != sums.Hashes[index] {
		return 0, 0, fmt.Errorf("%s does not match SHA256SUMS", index)
	}
	idx, err := desync.IndexFromReader(bytes.NewReader(indexData))
	if err != nil {
		return 0, 0, fmt.Errorf("%s: %w", index, err)
	}

	part := filepath.Join(vdir, a.Local+".part")
	seeds, have, err := d.seeds(ctx, sums, idx, a, part)
	if err != nil {
		return 0, 0, err
	}
	if len(seeds) == 0 {
		return 0, 0, errors.New("no installed copy could be used")
	}

	// The frames of the chunks the seeds lack. They stay until the file is
	// complete, so an interrupted run resumes where it stopped.
	url := d.SourceURL + a.Name
	var frames []frame
	if a.Compressed {
		if frames, err = readSeekTable(ctx, url, idx); err != nil {
			return 0, 0, err
		}
	} else {
		for _, c := range idx.Chunks {
			frames = append(frames, frame{c.Start, c.Size})
		}
	}
	framesPath := filepath.Join(vdir, a.Local+".frames")
	store, err := newFrameStore(ctx, url, framesPath, frames, idx, a.Compressed)
	if err != nil {
		return 0, 0, err
	}
	defer store.Close()
	spans, download := store.plan(have)
	missing, missingBytes := missingChunks(idx, have)
	fetch := humanBytes(download)
	if a.Compressed {
		fetch += " compressed"
	}
	if download == 0 && missing > 0 {
		fetch = "downloaded by an earlier run"
	}
	copies := "copies"
	if len(seeds) == 1 {
		copies = "copy"
	}
	say("Rebuilding %s from %d installed %s: %d of %d chunks (%s, %s) to download",
		a.Plain, len(seeds), copies, missing, len(idx.Chunks), humanBytes(missingBytes), fetch)
	if download > 0 {
		label := ""
		if download >= progressMin {
			label = "Downloading " + a.Plain + " (delta)"
		}
		p := newProgress(label)
		store.onFetch = func(done uint64) { p.set(int(done * 100 / download)) }
		if err := store.download(ctx, spans); err != nil {
			return 0, 0, fmt.Errorf("downloading from %s: %w", a.Name, err)
		}
		p.finish()
	}

	stats, err := desync.AssembleFile(ctx, part, idx, store, seeds,
		desync.AssembleOptions{N: 16, InvalidSeedAction: desync.InvalidSeedActionSkip})
	if err != nil {
		return 0, 0, fmt.Errorf("rebuilding %s: %w", a.Plain, err)
	}
	// Not hashed again here: desync checked every chunk it wrote against the
	// index, and the index was checked against the signed listing;
	// sysupdate checks the whole file when it installs it.
	if err := os.Rename(part, filepath.Join(vdir, a.Local)); err != nil {
		return 0, 0, err
	}
	_ = os.Remove(framesPath)
	return stats.BytesCopied + stats.BytesCloned, store.fetched.Load(), nil
}

// progressMin is the smallest download reported every 10%.
const progressMin = 16 << 20

// seeds finds an index of each installed copy: cached, as it never changes
// under the same name; otherwise the one published for that version while
// the server still lists it; otherwise made from the copy. It returns the
// seeds and the set of chunks they hold.
func (d *Delta) seeds(ctx context.Context, sums Sums, idx desync.Index, a *artifact, part string) ([]desync.Seed, map[desync.ChunkID]bool, error) {
	params := chunkers.ChunkerParams{Min: idx.Index.ChunkSizeMin, Avg: idx.Index.ChunkSizeAvg, Max: idx.Index.ChunkSizeMax}
	settings := chunkers.ChunkingSettings{ChunkerName: chunkers.DefaultChunkerName, ChunkerParams: params}
	suffix := fmt.Sprintf("@%d-%d-%d.caibx", params.Min/1024, params.Avg/1024, params.Max/1024)

	var bootLabel, bootDev string
	if d.booted != nil {
		bootLabel, bootDev = d.booted(d.PartLabels)
	}
	var seeds []desync.Seed
	have := map[desync.ChunkID]bool{}
	for _, c := range a.Copies {
		name := filepath.Base(c.Path)
		src := c.Path
		// The running /usr is read through dm-verity, which checks every
		// block against the signed root hash: desync need not check it.
		trusted := bootLabel != "" && c.Path == filepath.Join(d.PartLabels, bootLabel)
		if trusted {
			src = bootDev
		}
		seedIndex := filepath.Join(d.Cache, "seeds", c.Key+suffix)
		sidx, err := readIndex(seedIndex)
		if err != nil {
			sidx, err = d.publishedIndex(ctx, sums, c, params)
			if err == nil {
				err = writeIndex(seedIndex, sidx)
			}
		}
		if err != nil {
			say("Indexing %s", name)
			sidx, _, err = desync.IndexFromFile(ctx, src, runtime.NumCPU(), settings, desync.NullProgressBar{})
			if err == nil {
				err = writeIndex(seedIndex, sidx)
			}
			if err != nil {
				if ctx.Err() != nil {
					return nil, nil, ctx.Err()
				}
				say("Skipping %s: %v", name, err)
				continue
			}
		}
		if trusted {
			// An index made from the raw partition can run past the image's
			// end (the partition's padding), where the dm-verity device
			// ends: without a check, those chunks would fail the rebuild.
			if sidx, err = within(sidx, src); err != nil {
				say("Skipping %s: %v", name, err)
				continue
			}
		}
		fileSeed, err := desync.NewFileSeed(part, src, sidx, desync.IndexRegenerationSettings{ChunkingSettings: settings})
		if err != nil {
			say("Skipping %s: %v", name, err)
			continue
		}
		var seed desync.Seed = fileSeed
		if trusted {
			seed = &trustedSeed{fileSeed}
			say("Reading the running %s through dm-verity", c.Version)
		}
		seeds = append(seeds, seed)
		for _, ch := range sidx.Chunks {
			have[ch.ID] = true
		}
	}
	return seeds, have, nil
}

// within drops the chunks of idx that end past the end of file.
func within(idx desync.Index, file string) (desync.Index, error) {
	size, err := desync.GetFileSize(file)
	if err != nil {
		return idx, err
	}
	n := len(idx.Chunks)
	for n > 0 && idx.Chunks[n-1].Start+idx.Chunks[n-1].Size > size {
		n--
	}
	idx.Chunks = idx.Chunks[:n:n]
	return idx, nil
}

// publishedIndex fetches the index the server lists for an installed copy's
// version, checked against the signed listing.
func (d *Delta) publishedIndex(ctx context.Context, sums Sums, c installed, params chunkers.ChunkerParams) (desync.Index, error) {
	name := c.Transfer.listedIndex(sums, c.Version)
	if name == "" {
		return desync.Index{}, fmt.Errorf("%s is not listed", c.Version)
	}
	data, err := fetch(ctx, d.SourceURL+name)
	if err != nil {
		return desync.Index{}, err
	}
	if sha256Hex(data) != sums.Hashes[name] {
		return desync.Index{}, fmt.Errorf("%s does not match SHA256SUMS", name)
	}
	sidx, err := desync.IndexFromReader(bytes.NewReader(data))
	if err != nil {
		return desync.Index{}, fmt.Errorf("%s: %w", name, err)
	}
	if sidx.Index.ChunkSizeMin != params.Min || sidx.Index.ChunkSizeAvg != params.Avg || sidx.Index.ChunkSizeMax != params.Max {
		return desync.Index{}, fmt.Errorf("%s was chunked differently", name)
	}
	say("Using the published index for %s", filepath.Base(c.Path))
	return sidx, nil
}

func (d *Delta) writeDropin(transferName, version, vdir, pattern string) error {
	path := d.dropin(transferName)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	content := fmt.Sprintf(`# Written by fdms-update: %s was rebuilt from delta chunks.
[Source]
Path=file://%s/
MatchPattern=
MatchPattern=%s
`, version, vdir, pattern)
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, []byte(content), 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}
