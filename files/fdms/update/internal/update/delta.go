package update

// Delta downloads: before sysupdate acquires an update, rebuild each file it
// would download from the copies already installed (the /usr partitions,
// the system extensions, the kernel image and so on), downloading only the
// chunks they lack (desync, casync-compatible). A /run/sysupdate.d drop-in
// then points that file's transfer at the rebuilt copy, so sysupdate
// installs it from disk and still verifies the signature and checksum
// itself. Without it, sysupdate downloads the file as usual: nothing here
// can block an update, and each transfer stands on its own (rebuild.go).
//
// Server side (.github/scripts/publish-sysupdate.sh): for each file F big
// enough to be worth it, SHA256SUMS also lists F's chunk index, F.caibx (F
// uncompressed). F is published as a seekable F.zst (one zstd frame per
// chunk) when it compresses, with F's own hash listed as F.plain (never
// uploaded), and otherwise as F itself. The chunks are fetched from that
// file by range (frames.go).

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/ProtonMail/go-crypto/openpgp"
	"github.com/folbricht/desync"
)

// dropinName is our drop-in in each transfer's /run drop-in directory.
const dropinName = "50-fdms-delta.conf"

// usrTransfer is the transfer whose server is used for every file.
const usrTransfer = "81-gnomeos-usr.transfer"

// Delta holds the paths and settings. The FDMS_DELTA_* variables are only
// for testing without root.
type Delta struct {
	Root       string // where sysupdate.d and the targets are, normally /
	Boot       string // the boot partition (PathRelativeTo=boot)
	Cache      string // the rebuilt files, seed indexes and downloaded frames
	PartLabels string // /dev/disk/by-partlabel
	RunDir     string // the drop-ins go to <RunDir>/sysupdate.d
	SourceURL  string // the sysupdate directory, ending in /
	Keyring    string // for SHA256SUMS.gpg

	// verify checks SHA256SUMS against its signature (replaced in tests).
	verify func(sums, sig []byte, keyring string) error
	// booted finds the running /usr's label and dm-verity device (bootedUsr).
	booted func(partLabels string) (label, dev string)
}

func NewDelta() *Delta {
	root := env("FDMS_DELTA_ROOT", "/")
	d := &Delta{
		Root:       root,
		Boot:       env("FDMS_DELTA_BOOT", bootDir(root)),
		Cache:      env("FDMS_DELTA_CACHE", "/var/cache/fdms-delta"),
		PartLabels: env("FDMS_DELTA_PARTLABELS", "/dev/disk/by-partlabel"),
		RunDir:     env("FDMS_DELTA_RUNDIR", "/run"),
		verify:     verifySignature,
		booted:     bootedUsr,
	}
	d.configure(env("FDMS_DELTA_CONFIG", "/etc/fdms-delta.conf"))
	return d
}

// bootDir is where sysupdate's "boot" is mounted: the XBOOTLDR or, without
// one, the ESP, at /boot or /efi.
func bootDir(root string) string {
	for _, dir := range []string{"boot", "efi"} {
		if exists(filepath.Join(root, dir, "EFI")) {
			return filepath.Join(root, dir)
		}
	}
	return filepath.Join(root, "boot")
}

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func (d *Delta) dropin(transferName string) string {
	return filepath.Join(d.RunDir, "sysupdate.d", transferName+".d", dropinName)
}

// configure finds the sysupdate server in the /usr transfer and its
// drop-ins (e.g. gnome-build-meta's enable-local-repo.sh), overridable in
// config with SOURCE_URL= and KEYRING=.
func (d *Delta) configure(config string) {
	source := ""
	for _, t := range loadTransfers(d.Root, dropinName) {
		if t.Name == usrTransfer {
			source = t.SourcePath
		}
	}
	keyring := filepath.Join(d.Root, "usr/lib/systemd/import-pubring.pgp")
	if etc := filepath.Join(d.Root, "etc/systemd/import-pubring.pgp"); readable(etc) {
		keyring = etc
	}
	for key, value := range readConfig(config) {
		switch key {
		case "SOURCE_URL":
			source = value
		case "KEYRING":
			keyring = value
		}
	}
	d.SourceURL = strings.TrimSuffix(source, "/") + "/"
	d.Keyring = keyring
}

// Clean removes the drop-ins. With all (after the update is installed) it
// also removes the rebuilt files and the downloaded frames, and the seed
// indexes of copies no longer installed; otherwise they stay, for a retry.
func (d *Delta) Clean(all bool) {
	dropins, _ := filepath.Glob(filepath.Join(d.RunDir, "sysupdate.d", "*.transfer.d", dropinName))
	for _, f := range dropins {
		if os.Remove(f) == nil {
			_ = os.Remove(filepath.Dir(f))
		}
	}
	if len(dropins) > 0 {
		say("Removed the delta drop-ins; sysupdate uses %s directly", d.SourceURL)
	}
	if all {
		d.pruneVersions("")
		d.pruneSeeds()
	}
}

// pruneSeeds removes the seed indexes (<key>@<chunk sizes>.caibx) of copies
// no longer installed: each update leaves one per file it replaced.
func (d *Delta) pruneSeeds() {
	keys := map[string]bool{}
	for _, t := range loadTransfers(d.Root, dropinName) {
		for _, c := range d.installedCopies(t) {
			keys[c.Key] = true
		}
	}
	seeds, _ := filepath.Glob(filepath.Join(d.Cache, "seeds", "*.caibx"))
	for _, s := range seeds {
		name := filepath.Base(s)
		if at := strings.LastIndex(name, "@"); at < 0 || !keys[name[:at]] {
			_ = os.Remove(s)
		}
	}
}

// Sums is a parsed SHA256SUMS: file name -> hex SHA-256, in listing order.
type Sums struct {
	Names  []string
	Hashes map[string]string
}

func readable(path string) bool {
	f, err := os.Open(path)
	if err != nil {
		return false
	}
	f.Close()
	return true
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
	resp, err := rangeClient.Do(req) // with a timeout, unlike http.DefaultClient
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
