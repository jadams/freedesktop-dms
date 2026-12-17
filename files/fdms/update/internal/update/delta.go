package update

// Delta downloads for the /usr image: rebuild the newest image locally from
// the chunks that the installed /usr partitions already hold, downloading
// only the chunks they lack (desync, casync-compatible). Once it matches the
// signed SHA256SUMS, a /run/sysupdate.d drop-in points the /usr transfer at
// it, so systemd-sysupdate installs it from disk and still verifies the
// signature and checksum itself. Without it, sysupdate downloads the full
// image as usual; nothing here can block an update.
//
// Server side (.github/scripts/publish-sysupdate.sh): next to each
// usr-<arch>_<version>_<uuid>.raw.zst, SHA256SUMS lists the uncompressed
// image as ...raw's name with .erofs (never uploaded; only its hash is used)
// and its chunk index, ...erofs.caibx. The chunks are in a store next to the
// sysupdate directory: <...>/sysupdate/ -> <...>/chunks/.

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strings"
	"sync/atomic"
	"time"

	"github.com/ProtonMail/go-crypto/openpgp"
	"github.com/folbricht/desync"
	"github.com/folbricht/desync/pkg/chunkers"
)

const transfer = "81-gnomeos-usr.transfer"

// Delta holds the paths and settings. The FDMS_DELTA_* variables are only
// for testing without root.
type Delta struct {
	Cache      string // the rebuilt image, seed indexes and downloaded chunks
	PartLabels string // /dev/disk/by-partlabel
	DropinDir  string // the /usr transfer's drop-in directory in /run
	SourceURL  string // the sysupdate directory, ending in /
	StoreURL   string // the chunk store, ending in /
	Keyring    string // for SHA256SUMS.gpg

	// verify checks SHA256SUMS against its signature (replaced in tests).
	verify func(sums, sig []byte, keyring string) error
}

func NewDelta() *Delta {
	d := &Delta{
		Cache:      env("FDMS_DELTA_CACHE", "/var/cache/fdms-delta"),
		PartLabels: env("FDMS_DELTA_PARTLABELS", "/dev/disk/by-partlabel"),
		DropinDir:  filepath.Join(env("FDMS_DELTA_RUNDIR", "/run"), "sysupdate.d", transfer+".d"),
		verify:     verifySignature,
	}
	d.configure(env("FDMS_DELTA_CONFIG", "/etc/fdms-delta.conf"), "/")
	return d
}

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func (d *Delta) dropin() string { return filepath.Join(d.DropinDir, "50-fdms-delta.conf") }

// configure finds the sysupdate server in the transfer and its drop-ins
// (e.g. gnome-build-meta's enable-local-repo.sh), overridable in config
// with SOURCE_URL=, STORE_URL= and KEYRING=. root prefixes the system paths.
func (d *Delta) configure(config, root string) {
	source := lastPath(filepath.Join(root, "usr/lib/sysupdate.d", transfer))
	for _, dir := range []string{"etc", "run", "usr/local/lib"} {
		confs, _ := filepath.Glob(filepath.Join(root, dir, "sysupdate.d", transfer+".d", "*.conf"))
		slices.Sort(confs)
		for _, conf := range confs {
			if filepath.Base(conf) == filepath.Base(d.dropin()) && dir == "run" {
				continue
			}
			if p := lastPath(conf); p != "" {
				source = p
			}
		}
	}
	keyring := filepath.Join(root, "usr/lib/systemd/import-pubring.pgp")
	if etc := filepath.Join(root, "etc/systemd/import-pubring.pgp"); readable(etc) {
		keyring = etc
	}
	store := ""
	for key, value := range readConfig(config) {
		switch key {
		case "SOURCE_URL":
			source = value
		case "STORE_URL":
			store = value
		case "KEYRING":
			keyring = value
		}
	}
	d.SourceURL = strings.TrimSuffix(source, "/") + "/"
	if store == "" {
		store = strings.TrimSuffix(d.SourceURL, "sysupdate/") + "chunks/"
	}
	d.StoreURL = strings.TrimSuffix(store, "/") + "/"
	d.Keyring = keyring
}

func readable(path string) bool {
	f, err := os.Open(path)
	if err != nil {
		return false
	}
	f.Close()
	return true
}

// lastPath returns the last Path= of the [Source] section in a transfer or
// drop-in, "" if none. ([Target] has a Path= too, the partition's.)
func lastPath(file string) string {
	data, err := os.ReadFile(file)
	if err != nil {
		return ""
	}
	path, section := "", ""
	for line := range strings.SplitSeq(string(data), "\n") {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "[") && strings.HasSuffix(line, "]") {
			section = line
			continue
		}
		if v, ok := strings.CutPrefix(line, "Path="); ok && section == "[Source]" {
			path = strings.TrimSpace(v)
		}
	}
	return path
}

// readConfig reads KEY=VALUE lines (# comments, optional quotes).
func readConfig(file string) map[string]string {
	values := map[string]string{}
	data, err := os.ReadFile(file)
	if err != nil {
		return values
	}
	for line := range strings.SplitSeq(string(data), "\n") {
		line = strings.TrimSpace(line)
		key, value, ok := strings.Cut(line, "=")
		if !ok || strings.HasPrefix(line, "#") {
			continue
		}
		values[strings.TrimSpace(key)] = strings.Trim(strings.TrimSpace(value), `"'`)
	}
	return values
}

// Clean removes the drop-in. With all (after the update is installed) it also
// removes the rebuilt image and the downloaded chunks; otherwise they stay,
// for a retry.
func (d *Delta) Clean(all bool) {
	if err := os.Remove(d.dropin()); err == nil {
		_ = os.Remove(d.DropinDir)
		say("Removed the delta drop-in; sysupdate uses %s directly", d.SourceURL)
	}
	if all {
		d.pruneVersions("")
		_ = os.RemoveAll(filepath.Join(d.Cache, "chunks"))
		tmps, _ := filepath.Glob(filepath.Join(d.Cache, "tmp.*"))
		for _, t := range tmps {
			_ = os.RemoveAll(t)
		}
	}
}

// pruneVersions keeps the cache from growing: it removes rebuilt versions
// other than keep.
func (d *Delta) pruneVersions(keep string) {
	entries, _ := os.ReadDir(filepath.Join(d.Cache, "v"))
	for _, e := range entries {
		if e.Name() != keep {
			_ = os.RemoveAll(filepath.Join(d.Cache, "v", e.Name()))
		}
	}
}

// Sums is a parsed SHA256SUMS: file name -> hex SHA-256, in listing order.
type Sums struct {
	Names  []string
	Hashes map[string]string
}

func parseSums(data []byte) Sums {
	s := Sums{Hashes: map[string]string{}}
	for line := range strings.SplitSeq(string(data), "\n") {
		fields := strings.Fields(line)
		if len(fields) != 2 {
			continue
		}
		name := strings.TrimPrefix(fields[1], "*")
		s.Names = append(s.Names, name)
		s.Hashes[name] = fields[0]
	}
	return s
}

// sysupdateArch is sysupdate's %a for this machine.
func sysupdateArch() string {
	switch runtime.GOARCH {
	case "amd64":
		return "x86-64"
	default:
		return runtime.GOARCH
	}
}

// newest finds the newest /usr version in the listing and its chunk index:
// only the newest, because the drop-in limits sysupdate to the rebuilt
// image, so an older one would hold updates back. index is "" when that
// version has none.
func (s Sums) newest(arch string) (version, index string) {
	raw := regexp.MustCompile(`^usr-` + regexp.QuoteMeta(arch) + `_(.+)_[0-9a-f-]+\.raw(\.zst|\.xz)?$`)
	for _, name := range s.Names {
		if m := raw.FindStringSubmatch(name); m != nil && (version == "" || versionLess(version, m[1])) {
			version = m[1]
		}
	}
	if version == "" {
		return "", ""
	}
	return version, s.index(arch, version)
}

// index is the name of version's chunk index in the listing, "" if none.
func (s Sums) index(arch, version string) string {
	caibx := regexp.MustCompile(`^usr-` + regexp.QuoteMeta(arch) + `_` + regexp.QuoteMeta(version) + `_[0-9a-f-]+\.erofs\.caibx$`)
	for _, name := range s.Names {
		if caibx.MatchString(name) {
			return name
		}
	}
	return ""
}

// versionLess orders versions like sort -V: runs of digits compare as
// numbers, everything else byte by byte.
func versionLess(a, b string) bool {
	for a != "" && b != "" {
		da, db := digits(a), digits(b)
		if da > 0 && db > 0 {
			na, nb := strings.TrimLeft(a[:da], "0"), strings.TrimLeft(b[:db], "0")
			if len(na) != len(nb) {
				return len(na) < len(nb)
			}
			if na != nb {
				return na < nb
			}
			a, b = a[da:], b[db:]
			continue
		}
		if a[0] != b[0] {
			return a[0] < b[0]
		}
		a, b = a[1:], b[1:]
	}
	return len(a) < len(b)
}

func digits(s string) int {
	n := 0
	for n < len(s) && s[n] >= '0' && s[n] <= '9' {
		n++
	}
	return n
}

// Prepare rebuilds the newest /usr image and writes the drop-in. An error
// means sysupdate downloads the full image.
func (d *Delta) Prepare(ctx context.Context) error {
	for _, dir := range []string{"v", "seeds", "chunks"} {
		if err := os.MkdirAll(filepath.Join(d.Cache, dir), 0o755); err != nil {
			return err
		}
	}

	// 1. The signed listing, verified like sysupdate does.
	sumsData, err := fetch(ctx, d.SourceURL+"SHA256SUMS")
	if err != nil {
		return err
	}
	sig, err := fetch(ctx, d.SourceURL+"SHA256SUMS.gpg")
	if err != nil {
		return err
	}
	if err := d.verify(sumsData, sig, d.Keyring); err != nil {
		return fmt.Errorf("SHA256SUMS signature check failed: %w", err)
	}
	sums := parseSums(sumsData)

	// 2. The newest version, and its chunk index.
	version, index := sums.newest(sysupdateArch())
	if version == "" || index == "" {
		d.pruneVersions("")
		return errors.New("no delta index for the newest version")
	}
	image := strings.TrimSuffix(index, ".caibx")

	// 3. Nothing to do when that version is installed (booted or not yet).
	if exists(filepath.Join(d.PartLabels, "fdms_usr_"+version)) {
		d.pruneVersions("")
		_ = os.RemoveAll(filepath.Join(d.Cache, "chunks"))
		return fmt.Errorf("%s is installed", version)
	}

	vdir := filepath.Join(d.Cache, "v", version)
	if exists(filepath.Join(vdir, "ready")) {
		// Refresh the listing (it still names this version, or we would not be here).
		if err := writeListing(vdir, sumsData, sig); err != nil {
			return err
		}
		say("%s is ready", version)
		return d.writeDropin(version, vdir)
	}

	// 4. The index, checked against the signed listing.
	indexData, err := fetch(ctx, d.SourceURL+index)
	if err != nil {
		return err
	}
	if sha256Hex(indexData) != sums.Hashes[index] {
		return fmt.Errorf("%s does not match SHA256SUMS", index)
	}
	idx, err := desync.IndexFromReader(bytes.NewReader(indexData))
	if err != nil {
		return fmt.Errorf("%s: %w", index, err)
	}

	// 5. Seeds: the /usr partitions on disk.
	seeds, seedChunks, err := d.seeds(ctx, sums, idx, vdir, image)
	if err != nil {
		return err
	}
	if len(seeds) == 0 {
		// e.g. the live ISO: a delta would just be the full download, done twice
		return errors.New("no installed /usr partition to seed from")
	}

	// 6. Rebuild. Downloaded chunks stay in the cache store until the image is
	// complete, so an interrupted run resumes where it stopped.
	if err := os.MkdirAll(vdir, 0o755); err != nil {
		return err
	}
	missing, missingBytes := missingChunks(idx, seedChunks)
	say("Rebuilding %s from %d installed image(s): %d of %d chunks (%s) to download from %s",
		version, len(seeds), missing, len(idx.Chunks), humanBytes(missingBytes), d.StoreURL)
	part := filepath.Join(vdir, image+".part")
	stats, err := d.assemble(ctx, part, idx, seeds, version, missingBytes)
	if err != nil {
		return fmt.Errorf("rebuilding %s: %w", image, err)
	}
	// Not hashed again here: desync checked every chunk it wrote, from the
	// store or from a seed, against the index, and the index against the
	// signed listing; sysupdate checks the whole image when it installs it.
	if err := os.Rename(part, filepath.Join(vdir, image)); err != nil {
		return err
	}
	if err := writeListing(vdir, sumsData, sig); err != nil {
		return err
	}
	if err := os.WriteFile(filepath.Join(vdir, "ready"), nil, 0o644); err != nil {
		return err
	}
	d.pruneVersions(version)
	_ = os.RemoveAll(filepath.Join(d.Cache, "chunks"))
	say("%s is ready to install: %s from installed images, %s downloaded",
		version, humanBytes(stats.BytesCopied+stats.BytesCloned), humanBytes(int64ToU(stats.BytesTotal)-stats.BytesCopied-stats.BytesCloned))
	return d.writeDropin(version, vdir)
}

func int64ToU(n int64) uint64 {
	if n < 0 {
		return 0
	}
	return uint64(n)
}

func exists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func writeListing(vdir string, sums, sig []byte) error {
	if err := os.WriteFile(filepath.Join(vdir, "SHA256SUMS"), sums, 0o644); err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(vdir, "SHA256SUMS.gpg"), sig, 0o644)
}

func (d *Delta) writeDropin(version, vdir string) error {
	if err := os.MkdirAll(d.DropinDir, 0o755); err != nil {
		return err
	}
	content := fmt.Sprintf(`# Written by fdms-update: %s was rebuilt from delta chunks.
[Source]
Path=file://%s/
MatchPattern=
MatchPattern=usr-%%a_@v_@u.erofs
`, version, vdir)
	tmp := d.dropin() + ".tmp"
	if err := os.WriteFile(tmp, []byte(content), 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, d.dropin())
}

// seeds finds the index of each installed /usr partition, once: its
// contents never change while its label (which names the version) stays the
// same. The index is the one published for that version while the server
// still lists it, and otherwise made from the partition. It returns the
// seeds and the set of chunks they hold.
func (d *Delta) seeds(ctx context.Context, sums Sums, idx desync.Index, vdir, image string) ([]desync.Seed, map[desync.ChunkID]bool, error) {
	params := chunkers.ChunkerParams{Min: idx.Index.ChunkSizeMin, Avg: idx.Index.ChunkSizeAvg, Max: idx.Index.ChunkSizeMax}
	settings := chunkers.ChunkingSettings{ChunkerName: chunkers.DefaultChunkerName, ChunkerParams: params}
	suffix := fmt.Sprintf("@%d-%d-%d", params.Min/1024, params.Avg/1024, params.Max/1024)
	dst := filepath.Join(vdir, image+".part")

	devs, _ := filepath.Glob(filepath.Join(d.PartLabels, "fdms_usr_*"))
	var seeds []desync.Seed
	have := map[desync.ChunkID]bool{}
	keep := map[string]bool{}
	for _, dev := range devs {
		label := filepath.Base(dev)
		if strings.HasPrefix(label, "fdms_usr_v_") || label == "fdms_usr_empty" {
			continue
		}
		seedIndex := filepath.Join(d.Cache, "seeds", label+suffix+".caibx")
		keep[filepath.Base(seedIndex)] = true
		sidx, err := readIndex(seedIndex)
		if err != nil {
			sidx, err = d.publishedIndex(ctx, sums, strings.TrimPrefix(label, "fdms_usr_"), params)
			if err == nil {
				err = writeIndex(seedIndex, sidx)
			}
		}
		if err != nil {
			say("Indexing %s", label)
			sidx, _, err = desync.IndexFromFile(ctx, dev, runtime.NumCPU(), settings, desync.NullProgressBar{})
			if err == nil {
				err = writeIndex(seedIndex, sidx)
			}
			if err != nil {
				if ctx.Err() != nil {
					return nil, nil, ctx.Err()
				}
				say("Skipping %s: %v", label, err)
				continue
			}
		}
		seed, err := desync.NewFileSeed(dst, dev, sidx, desync.IndexRegenerationSettings{ChunkingSettings: settings})
		if err != nil {
			say("Skipping %s: %v", label, err)
			continue
		}
		seeds = append(seeds, seed)
		for _, c := range sidx.Chunks {
			have[c.ID] = true
		}
	}
	// Drop seed indexes of partitions that are gone or were rewritten.
	old, _ := filepath.Glob(filepath.Join(d.Cache, "seeds", "*"))
	for _, f := range old {
		if !keep[filepath.Base(f)] {
			_ = os.Remove(f)
		}
	}
	return seeds, have, nil
}

// publishedIndex fetches the chunk index the server lists for version,
// checked against the signed listing.
func (d *Delta) publishedIndex(ctx context.Context, sums Sums, version string, params chunkers.ChunkerParams) (desync.Index, error) {
	name := sums.index(sysupdateArch(), version)
	if name == "" {
		return desync.Index{}, fmt.Errorf("%s is not listed", version)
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
	say("Using the published index of %s", version)
	return sidx, nil
}

func readIndex(path string) (desync.Index, error) {
	f, err := os.Open(path)
	if err != nil {
		return desync.Index{}, err
	}
	defer f.Close()
	return desync.IndexFromReader(f)
}

func writeIndex(path string, idx desync.Index) error {
	tmp := path + ".tmp"
	f, err := os.Create(tmp)
	if err != nil {
		return err
	}
	if _, err := idx.WriteTo(f); err != nil {
		f.Close()
		os.Remove(tmp)
		return err
	}
	if err := f.Close(); err != nil {
		os.Remove(tmp)
		return err
	}
	return os.Rename(tmp, path)
}

// missingChunks counts the distinct chunks of idx that no seed holds, and
// their size: what the rebuild downloads.
func missingChunks(idx desync.Index, have map[desync.ChunkID]bool) (int, uint64) {
	seen := map[desync.ChunkID]bool{}
	var n int
	var size uint64
	for _, c := range idx.Chunks {
		if have[c.ID] || seen[c.ID] {
			continue
		}
		seen[c.ID] = true
		n++
		size += c.Size
	}
	return n, size
}

func (d *Delta) assemble(ctx context.Context, part string, idx desync.Index, seeds []desync.Seed, version string, missingBytes uint64) (*desync.ExtractStats, error) {
	opts := desync.NewStoreOptionsWithDefaults()
	opts.N = 16
	opts.Timeout = time.Minute
	storeURL, err := url.Parse(d.StoreURL)
	if err != nil {
		return nil, err
	}
	remote, err := desync.NewRemoteHTTPStore(storeURL, opts)
	if err != nil {
		return nil, err
	}
	sizes := map[desync.ChunkID]uint64{}
	for _, c := range idx.Chunks {
		sizes[c.ID] = c.Size
	}
	counted := &countingStore{Store: remote, sizes: sizes, total: missingBytes, progress: newProgress("Downloading " + version + " (delta)")}
	local, err := desync.NewLocalStore(filepath.Join(d.Cache, "chunks"), opts)
	if err != nil {
		return nil, err
	}
	store := desync.NewCache(counted, local)
	defer store.Close()
	stats, err := desync.AssembleFile(ctx, part, idx, store, seeds,
		desync.AssembleOptions{N: 16, InvalidSeedAction: desync.InvalidSeedActionSkip})
	if err == nil && missingBytes > 0 {
		counted.progress.finish()
	}
	return stats, err
}

// countingStore reports the download progress, by the size of the chunks
// fetched from the remote store.
type countingStore struct {
	desync.Store
	sizes    map[desync.ChunkID]uint64
	total    uint64
	fetched  atomic.Uint64
	progress *progress
}

func (s *countingStore) GetChunk(id desync.ChunkID) (*desync.Chunk, error) {
	c, err := s.Store.GetChunk(id)
	if err == nil && s.total > 0 {
		done := s.fetched.Add(s.sizes[id])
		s.progress.set(int(done * 100 / s.total))
	}
	return c, err
}

func fetch(ctx context.Context, url string) ([]byte, error) {
	var lastErr error
	for attempt := range 3 {
		if attempt > 0 {
			select {
			case <-ctx.Done():
				return nil, ctx.Err()
			case <-time.After(time.Duration(attempt) * time.Second):
			}
		}
		data, err := fetchOnce(ctx, url)
		if err == nil {
			return data, nil
		}
		lastErr = err
	}
	return nil, lastErr
}

func fetchOnce(ctx context.Context, url string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("%s: %s", url, resp.Status)
	}
	return io.ReadAll(resp.Body)
}

// verifySignature checks a detached OpenPGP signature (binary or armored)
// against the keyring sysupdate uses, import-pubring.pgp.
func verifySignature(signed, sig []byte, keyring string) error {
	f, err := os.Open(keyring)
	if err != nil {
		return err
	}
	defer f.Close()
	keys, err := openpgp.ReadKeyRing(f)
	if err != nil {
		if _, err2 := f.Seek(0, io.SeekStart); err2 != nil {
			return err
		}
		if keys, err = openpgp.ReadArmoredKeyRing(f); err != nil {
			return fmt.Errorf("%s: %w", keyring, err)
		}
	}
	check := openpgp.CheckDetachedSignature
	if bytes.HasPrefix(bytes.TrimSpace(sig), []byte("-----BEGIN PGP")) {
		check = openpgp.CheckArmoredDetachedSignature
	}
	_, err = check(keys, bytes.NewReader(signed), bytes.NewReader(sig), nil)
	return err
}

func sha256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

func humanBytes(n uint64) string {
	switch {
	case n >= 1<<30:
		return fmt.Sprintf("%.1f GiB", float64(n)/(1<<30))
	case n >= 1<<20:
		return fmt.Sprintf("%.1f MiB", float64(n)/(1<<20))
	case n >= 1<<10:
		return fmt.Sprintf("%.1f KiB", float64(n)/(1<<10))
	default:
		return fmt.Sprintf("%d B", n)
	}
}
