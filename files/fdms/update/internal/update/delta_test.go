package update

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/ProtonMail/go-crypto/openpgp"
	"github.com/folbricht/desync"
	"github.com/folbricht/desync/pkg/chunkers"
	"github.com/godbus/dbus/v5"
	"github.com/klauspost/compress/zstd"
)

const usrTransferText = `[Transfer]
ProtectVersion=%A

[Source]
Type=url-file
Path=SERVER
MatchPattern=usr-%a_@v_@u.raw \
             usr-%a_@v_@u.raw.zst

[Target]
Type=partition
Path=/
MatchPattern=fdms_usr_@v
`

func TestPatterns(t *testing.T) {
	arch := sysupdateArch()
	for _, tc := range []struct {
		pattern, name, version string
		match                  bool
	}{
		{"usr-%a_@v_@u.raw.zst", "usr-" + arch + "_c.7_0ff4-31d2.raw.zst", "c.7", true},
		{"usr-%a_@v_@u.raw", "usr-" + arch + "_c.7_0ff4-31d2.raw.zst", "c.7", false},
		{"usr-%a_@v_@u.raw.zst", "usr-" + arch + "_c.70_0ff4-31d2.raw.zst", "c.7", false},
		{"gnomeos_@v+@l-@d.efi", "gnomeos_nightly.20261216.5+2-1.efi", "nightly.20261216.5", true},
		{"gnomeos_@v.efi", "gnomeos_nightly.20261216.5+2-1.efi", "", false},
		{"fdms_usr_@v", "fdms_usr_v_c.7", "", false},
		{"fdms_usr_@v", "fdms_usr_c.7", "c.7", true},
		{"fdms_usr_v_@v", "fdms_usr_v_c.7", "c.7", true},
	} {
		m := patternRegexp(tc.pattern, arch, "").FindStringSubmatch(tc.name)
		if got := m != nil && m[1] == tc.version; got != tc.match {
			t.Errorf("%s ~ %s: %q, want version %q: %v", tc.pattern, tc.name, m, tc.version, tc.match)
		}
	}
}

func TestConfigure(t *testing.T) {
	root := t.TempDir()
	write(t, filepath.Join(root, "usr/lib/sysupdate.d", usrTransfer), strings.Replace(usrTransferText, "SERVER", "https://example.org/nightly/sysupdate/", 1))
	d := &Delta{Root: root, RunDir: filepath.Join(root, "run")}
	d.configure()
	if d.SourceURL != "https://example.org/nightly/sysupdate/" {
		t.Errorf("from the transfer: %q", d.SourceURL)
	}
	if d.Keyring != filepath.Join(root, "usr/lib/systemd/import-pubring.pgp") {
		t.Errorf("keyring %q", d.Keyring)
	}

	// Drop-ins override the transfer (the last one wins), except ours.
	write(t, filepath.Join(root, "etc/sysupdate.d", usrTransfer+".d", "10-local.conf"), "[Source]\nPath=http://10.0.0.1/os/sysupdate\n")
	write(t, d.dropin(usrTransfer), "[Source]\nPath=file:///var/cache/fdms-delta/v/c.2/\n")
	write(t, filepath.Join(root, "etc/systemd/import-pubring.pgp"), "key")
	d.configure()
	if d.SourceURL != "http://10.0.0.1/os/sysupdate/" {
		t.Errorf("from the drop-in: %q", d.SourceURL)
	}
	if d.Keyring != filepath.Join(root, "etc/systemd/import-pubring.pgp") {
		t.Errorf("keyring %q", d.Keyring)
	}
}

func TestFeatures(t *testing.T) {
	root := t.TempDir()
	write(t, filepath.Join(root, "usr/lib/sysupdate.d/a.feature"), "[Feature]\nDescription=A\nEnabled=yes\n")
	write(t, filepath.Join(root, "usr/lib/sysupdate.d/b.feature"), "[Feature]\nDescription=B\n")
	write(t, filepath.Join(root, "usr/lib/sysupdate.d/c.feature"), "[Feature]\nDescription=C\n")
	write(t, filepath.Join(root, "etc/sysupdate.d/c.feature.d/enable.conf"), "[Feature]\nEnabled=true\n")
	write(t, filepath.Join(root, "etc/sysupdate.d/a.feature.d/disable.conf"), "[Feature]\nEnabled=no\n")
	for name, want := range map[string]bool{"a": false, "b": false, "c": true, "missing": false} {
		if got := featureEnabled(root, name); got != want {
			t.Errorf("feature %s enabled: %v, want %v", name, got, want)
		}
	}
	if (transfer{}).enabled(root) != true || (transfer{Features: []string{"c", "b"}}).enabled(root) {
		t.Error("a transfer needs all its features")
	}
}

// seekable compresses data one frame per chunk of idx, with a seek table,
// like seekable-zstd.py.
func seekable(t *testing.T, data []byte, idx desync.Index) []byte {
	enc, err := zstd.NewWriter(nil, zstd.WithEncoderLevel(zstd.SpeedBestCompression))
	if err != nil {
		t.Fatal(err)
	}
	le := binary.LittleEndian
	var out, table []byte
	for _, c := range idx.Chunks {
		f := enc.EncodeAll(data[c.Start:c.Start+c.Size], nil)
		out = append(out, f...)
		table = le.AppendUint32(le.AppendUint32(table, uint32(len(f))), uint32(c.Size))
	}
	table = le.AppendUint32(append(le.AppendUint32(table, uint32(len(idx.Chunks))), 0), seekableMagic)
	out = le.AppendUint32(le.AppendUint32(out, skippableMagic), uint32(len(table)))
	return append(out, table...)
}

// server publishes files as publish-sysupdate.sh does.
type server struct {
	t     *testing.T
	dir   string
	lines []string
}

func (s *server) index(name string, data []byte) (desync.Index, []byte) {
	path := filepath.Join(s.t.TempDir(), name)
	write(s.t, path, string(data))
	idx, _, err := desync.IndexFromFile(context.Background(), path, 2, chunkers.DefaultChunkingSettings(), desync.NullProgressBar{})
	if err != nil {
		s.t.Fatal(err)
	}
	var buf bytes.Buffer
	if _, err := idx.WriteTo(&buf); err != nil {
		s.t.Fatal(err)
	}
	return idx, buf.Bytes()
}

// publish adds plain (with its index, when indexed): as a seekable
// plain.zst if compressed.
func (s *server) publish(plain string, data []byte, compressed, indexed bool) desync.Index {
	idx, indexData := s.index(plain, data)
	if indexed {
		s.add(plain+".caibx", indexData)
	}
	if !compressed {
		s.add(plain, data)
		return idx
	}
	zst := seekable(s.t, data, idx)
	if dec, _ := zstd.NewReader(nil); dec != nil { // still an ordinary .zst
		if got, err := dec.DecodeAll(zst, nil); err != nil || !bytes.Equal(got, data) {
			s.t.Fatalf("%s.zst does not decompress to %s (%v)", plain, plain, err)
		}
		dec.Close()
	}
	s.add(plain+".zst", zst)
	if indexed {
		s.lines = append(s.lines, sha256Hex(data)+"  "+plain+".plain")
	}
	return idx
}

func (s *server) add(name string, data []byte) {
	write(s.t, filepath.Join(s.dir, name), string(data))
	s.lines = append(s.lines, sha256Hex(data)+"  "+name)
}

func random(rng *rand.Rand, n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(rng.Uint32())
	}
	return b
}

// changed is old with a new stretch in the middle and a new tail.
func changed(rng *rand.Rand, old []byte) []byte {
	mid := len(old) / 3
	next := append(append([]byte{}, old[:mid]...), random(rng, 150<<10)...)
	next = append(next, old[mid+50<<10:]...)
	return append(next, random(rng, 100<<10)...)
}

// TestPrepare rebuilds c.2's files from the c.1 copies installed by several
// transfers, as publish-sysupdate.sh publishes them: /usr (a partition) and
// an extension from seekable .zst files, the kernel image from its plain
// .efi, and one file that two transfers install (one has a copy). The
// installed /usr's index is published (correct, wrong or not at all):
// Prepare uses it, or indexes the partition itself.
func TestPrepare(t *testing.T) {
	for _, published := range []string{"listed", "wrong", "unlisted"} {
		t.Run(published, func(t *testing.T) { testPrepare(t, published, true) })
	}
	// A server without range requests: no delta (the full download follows).
	t.Run("no ranges", func(t *testing.T) { testPrepare(t, "listed", false) })
}

func testPrepare(t *testing.T, published string, ranges bool) {
	ctx := context.Background()
	dir := t.TempDir()
	root, boot, parts := filepath.Join(dir, "root"), filepath.Join(dir, "boot"), filepath.Join(dir, "partlabels")
	sysupdate := filepath.Join(root, "usr/lib/sysupdate.d")
	srv := &server{t: t, dir: filepath.Join(dir, "srv/nightly/sysupdate")}
	arch := sysupdateArch()
	rng := rand.New(rand.NewPCG(1, 2))

	// What is installed: c.1 of everything.
	files := map[string][2][]byte{} // name -> c.1, c.2
	for name, size := range map[string]int{"usr": 3 << 20, "ext": 1 << 20, "kernel": 1 << 20, "mods": 1 << 20, "off": 1 << 20} {
		old := random(rng, size)
		files[name] = [2][]byte{old, changed(rng, old)}
	}
	write(t, filepath.Join(parts, "fdms_usr_c.1"), string(files["usr"][0]))
	write(t, filepath.Join(parts, "fdms_usr_v_c.1"), "verity")
	write(t, filepath.Join(parts, "fdms_usr_empty"), "")
	write(t, filepath.Join(root, "var/lib/extensions/ext_c.1.raw"), string(files["ext"][0]))
	write(t, filepath.Join(root, "var/lib/extensions/off_c.1.raw"), string(files["off"][0]))
	write(t, filepath.Join(boot, "EFI/Linux/gnomeos_c.1+2-1.efi"), string(files["kernel"][0]))
	write(t, filepath.Join(boot, "EFI/Linux/gnomeos_c.1.efi.extra.d/mods.raw"), string(files["mods"][0]))

	transfers := map[string]string{
		usrTransfer: usrTransferText,
		"40-ext.transfer": `[Transfer]
Features=ext
[Source]
Type=url-file
Path=SERVER
MatchPattern=ext-%a_@v.raw ext-%a_@v.raw.xz ext-%a_@v.raw.zst
[Target]
Type=regular-file
Path=/var/lib/extensions/
MatchPattern=ext_@v.raw
`,
		"40-off.transfer": `[Transfer]
Features=off
[Source]
Type=url-file
Path=SERVER
MatchPattern=off-%a_@v.raw.zst
[Target]
Type=regular-file
Path=/var/lib/extensions/
MatchPattern=off_@v.raw
`,
		"40-mods.transfer": `[Source]
Type=url-file
Path=SERVER
MatchPattern=mods-%a_@v.raw.zst
[Target]
Type=regular-file
Path=/var/lib/extensions/
MatchPattern=mods_@v.raw
`,
		"40-mods-initrd.transfer": `[Source]
Type=url-file
Path=SERVER
MatchPattern=mods-%a_@v.raw.zst
[Target]
Type=regular-file
Path=/EFI/Linux
PathRelativeTo=boot
MatchPattern=gnomeos_@v.efi.extra.d/mods.raw
`,
		"90-kernel.transfer": `[Source]
Type=url-file
Path=SERVER
MatchPattern=gnomeos-%a_@v.efi gnomeos-%a_@v.efi.xz
[Target]
Type=regular-file
Path=/EFI/Linux
PathRelativeTo=boot
MatchPattern=gnomeos_@v+@l-@d.efi \
             gnomeos_@v+@l.efi \
             gnomeos_@v.efi
`,
	}
	for name, text := range transfers {
		write(t, filepath.Join(sysupdate, name), text)
	}
	write(t, filepath.Join(sysupdate, "ext.feature"), "[Feature]\nEnabled=yes\n")
	write(t, filepath.Join(sysupdate, "off.feature"), "[Feature]\nDescription=Off\n")

	// Published: c.2 of everything, and c.1's /usr index.
	usr := "usr-" + arch + "_c.2_0123-abcd.raw"
	idx := map[string]desync.Index{
		"usr":    srv.publish(usr, files["usr"][1], true, true),
		"ext":    srv.publish("ext-"+arch+"_c.2.raw", files["ext"][1], true, true),
		"off":    srv.publish("off-"+arch+"_c.2.raw", files["off"][1], true, true),
		"mods":   srv.publish("mods-"+arch+"_c.2.raw", files["mods"][1], true, true),
		"kernel": srv.publish("gnomeos-"+arch+"_c.2.efi", files["kernel"][1], false, true),
	}
	oldUsr := "usr-" + arch + "_c.1_4567-ef01.raw"
	oldIdx, oldIndexData := srv.index(oldUsr, files["usr"][0])
	write(t, filepath.Join(srv.dir, oldUsr+".caibx"), string(oldIndexData))
	switch published {
	case "listed":
		srv.lines = append(srv.lines, sha256Hex(oldIndexData)+"  "+oldUsr+".caibx")
	case "wrong":
		srv.lines = append(srv.lines, sha256Hex([]byte("other"))+"  "+oldUsr+".caibx")
	}
	sums := strings.Join(srv.lines, "\n") + "\n"
	write(t, filepath.Join(srv.dir, "SHA256SUMS"), sums)
	write(t, filepath.Join(srv.dir, "SHA256SUMS.gpg"), "signature")

	var mu sync.Mutex
	requests := map[string]int{} // file -> range requests for its frames
	fileServer := http.FileServer(http.Dir(filepath.Join(dir, "srv")))
	httpServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !ranges {
			r.Header.Del("Range")
		}
		mu.Lock()
		if rg := r.Header.Get("Range"); rg != "" && !strings.HasPrefix(rg, "bytes=-") || strings.HasSuffix(r.URL.Path, oldUsr+".caibx") {
			requests[filepath.Base(r.URL.Path)]++
		}
		mu.Unlock()
		fileServer.ServeHTTP(w, r)
	}))
	defer httpServer.Close()
	source := httpServer.URL + "/nightly/sysupdate/"
	for name, text := range transfers {
		write(t, filepath.Join(sysupdate, name), strings.Replace(text, "SERVER", source, 1))
	}

	d := &Delta{
		Root:       root,
		Boot:       boot,
		Cache:      filepath.Join(dir, "cache"),
		PartLabels: parts,
		RunDir:     filepath.Join(dir, "run"),
		// c.1 is "running": its seed is trusted, not checked by desync.
		booted: func(string) (string, string) { return "fdms_usr_c.1", filepath.Join(parts, "fdms_usr_c.1") },
		verify: func(s, sig []byte, _ string) error {
			if string(s) != sums || string(sig) != "signature" {
				t.Error("verify got the wrong listing")
			}
			return nil
		},
	}
	d.configure()
	if d.SourceURL != source {
		t.Fatalf("source %q", d.SourceURL)
	}
	pointed, err := d.Prepare(ctx, "c.2")
	if !ranges {
		dropins, _ := filepath.Glob(filepath.Join(d.RunDir, "sysupdate.d/*/*"))
		if err == nil || !strings.Contains(err.Error(), "could be rebuilt") || len(dropins) > 0 {
			t.Errorf("Prepare without range requests: %v, drop-ins %v", err, dropins)
		}
		return
	}
	if err != nil || pointed != 5 {
		t.Fatalf("Prepare: %d transfers pointed, %v; want 5", pointed, err)
	}

	vdir := filepath.Join(d.Cache, "v/c.2")
	for name, local := range map[string]string{
		"usr":    usr + ".plain",
		"ext":    "ext-" + arch + "_c.2.raw.plain",
		"mods":   "mods-" + arch + "_c.2.raw.plain",
		"kernel": "gnomeos-" + arch + "_c.2.efi",
	} {
		got, err := os.ReadFile(filepath.Join(vdir, local))
		if err != nil || !bytes.Equal(got, files[name][1]) {
			t.Errorf("rebuilt %s differs (%v)", local, err)
		}
		if exists(filepath.Join(vdir, local+".frames")) {
			t.Errorf("downloaded frames of %s kept after the rebuild", local)
		}
		// One request per run of neighbouring frames c.1 lacks.
		listed := strings.TrimSuffix(local, ".plain")
		if strings.HasSuffix(local, ".plain") {
			listed += ".zst"
		}
		if n := requests[listed]; n == 0 || n >= len(idx[name].Chunks) {
			t.Errorf("%s: %d range requests for %d chunks", listed, n, len(idx[name].Chunks))
		}
	}
	if n := requests["off-"+arch+"_c.2.raw.zst"]; n > 0 || exists(d.dropin("40-off.transfer")) {
		t.Error("the transfer of a disabled feature was rebuilt")
	}
	for name, pattern := range map[string]string{
		usrTransfer:               "usr-%a_@v_@u.raw.plain",
		"40-ext.transfer":         "ext-%a_@v.raw.plain",
		"40-mods.transfer":        "mods-%a_@v.raw.plain",
		"40-mods-initrd.transfer": "mods-%a_@v.raw.plain",
		"90-kernel.transfer":      "gnomeos-%a_@v.efi",
	} {
		dropin, err := os.ReadFile(d.dropin(name))
		if err != nil || !strings.Contains(string(dropin), "Path=file://"+vdir+"/\n") ||
			!strings.Contains(string(dropin), "MatchPattern=\nMatchPattern="+pattern+"\n") {
			t.Errorf("%s drop-in: %q (%v)", name, dropin, err)
		}
	}
	for _, f := range []string{"SHA256SUMS", "SHA256SUMS.gpg"} {
		if !exists(filepath.Join(vdir, f)) {
			t.Errorf("no %s", f)
		}
	}
	seeds, _ := filepath.Glob(filepath.Join(d.Cache, "seeds/fdms_usr_c.1@*.caibx"))
	if len(seeds) != 1 {
		t.Fatalf("seed indexes: %v", seeds)
	}
	// From the server when listed (the same as the partition's), otherwise
	// made from the partition: the same index either way.
	seed, err := readIndex(seeds[0])
	if err != nil || len(seed.Chunks) != len(oldIdx.Chunks) {
		t.Errorf("seed index: %d chunks (%v), want %d", len(seed.Chunks), err, len(oldIdx.Chunks))
	}
	want := map[string]int{"listed": 1, "wrong": 1, "unlisted": 0}[published]
	if n := requests[oldUsr+".caibx"]; n != want {
		t.Errorf("fetched c.1's /usr index %d times, want %d", n, want)
	}

	// Again: the rebuilt files are reused, nothing is downloaded.
	d.Clean(false)
	if exists(d.dropin(usrTransfer)) {
		t.Error("Clean kept a drop-in")
	}
	clear(requests)
	if pointed, err := d.Prepare(ctx, "c.2"); err != nil || pointed != 5 || len(requests) != 0 {
		t.Errorf("second Prepare: %d, %v, requests %v", pointed, err, requests)
	}

	// One drop-in cannot be written: none stay.
	d.Clean(false)
	blocked := filepath.Dir(d.dropin("90-kernel.transfer"))
	write(t, blocked, "")
	if pointed, err := d.Prepare(ctx, "c.2"); err == nil || pointed != 0 {
		t.Errorf("Prepare with a blocked drop-in: %d, %v", pointed, err)
	}
	if left, _ := filepath.Glob(filepath.Join(d.RunDir, "sysupdate.d/*/*")); len(left) > 0 {
		t.Errorf("drop-ins left after an error: %v", left)
	}
	if err := os.Remove(blocked); err != nil {
		t.Fatal(err)
	}

	// /usr at c.2 already: the others are still rebuilt.
	stale := filepath.Join(d.Cache, "seeds", "fdms_usr_c.0@16-64-256.caibx")
	write(t, stale, "")
	d.Clean(true)
	if exists(vdir) || exists(d.dropin(usrTransfer)) {
		t.Error("Clean(true) kept the files or a drop-in")
	}
	if exists(stale) || !exists(seeds[0]) {
		t.Error("Clean(true) kept the seed index of a copy no longer installed, or removed an installed one's")
	}
	write(t, filepath.Join(parts, "fdms_usr_c.2"), string(files["usr"][1]))
	if pointed, err := d.Prepare(ctx, "c.2"); err != nil || pointed != 4 || exists(d.dropin(usrTransfer)) {
		t.Errorf("Prepare with /usr at c.2: %d, %v", pointed, err)
	}
}

// TestPlan merges the frames to fetch into requests: neighbours, and runs
// up to mergeGap apart, bringing the gap along.
func TestPlan(t *testing.T) {
	const size = 40 << 10
	var idx desync.Index
	var frames []frame
	for i := range 10 {
		var id desync.ChunkID
		id[0] = byte(i + 1)
		idx.Chunks = append(idx.Chunks, desync.IndexChunk{ID: id, Start: uint64(i * size), Size: size})
		frames = append(frames, frame{uint64(i * size), size})
	}
	s, err := newFrameStore(context.Background(), "http://example.org/f", filepath.Join(t.TempDir(), "frames"), frames, idx, false)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	need := map[int]bool{0: true, 1: true, 3: true, 6: true, 9: true}
	have := map[desync.ChunkID]bool{}
	for i, c := range idx.Chunks {
		if !need[i] {
			have[c.ID] = true
		}
	}
	spans, total := s.plan(have)
	// 0-1 and 3 are one frame (40 KiB) apart: one request with frame 2. 6 is
	// two frames (80 KiB) past 3, and 9 two past 6: requests of their own.
	want := []span{{0, 4 * size}, {6 * size, size}, {9 * size, size}}
	if !slices.Equal(spans, want) || total != 6*size {
		t.Errorf("plan = %v, %d bytes; want %v, %d", spans, total, want, 6*size)
	}
	if !s.local[2] || s.local[4] {
		t.Error("the frames fetched in a gap are not marked as fetched")
	}
}

// TestGetChunkCancelled: a frame GetChunk fetches itself (a seed turned out
// invalid) stops with the rebuild's context, not after its retries.
func TestGetChunkCancelled(t *testing.T) {
	var idx desync.Index
	idx.Chunks = []desync.IndexChunk{{ID: desync.ChunkID{1}, Size: 16}}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	s, err := newFrameStore(ctx, "http://127.0.0.1:1/f", filepath.Join(t.TempDir(), "frames"), []frame{{0, 16}}, idx, false)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if _, err := s.GetChunk(idx.Chunks[0].ID); !errors.Is(err, context.Canceled) {
		t.Errorf("GetChunk after cancel: %v, want context.Canceled", err)
	}
}

// TestGetChunkConcurrent: concurrent GetChunk calls for the same uncached
// frame fetch it once and do not race on the frames file.
func TestGetChunkConcurrent(t *testing.T) {
	data := bytes.Repeat([]byte("abcd"), 4096)
	c := desync.NewChunk(data)
	idx := desync.Index{Chunks: []desync.IndexChunk{{ID: c.ID(), Start: 0, Size: uint64(len(data))}}}

	var hits atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		time.Sleep(50 * time.Millisecond)
		http.ServeContent(w, r, "f", time.Time{}, bytes.NewReader(data))
	}))
	defer srv.Close()

	s, err := newFrameStore(context.Background(), srv.URL+"/f", filepath.Join(t.TempDir(), "frames"),
		[]frame{{0, uint64(len(data))}}, idx, false)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()

	const workers = 16
	start := make(chan struct{})
	errs := make(chan error, workers)
	var wg sync.WaitGroup
	for range workers {
		wg.Go(func() {
			<-start
			got, err := s.GetChunk(c.ID())
			if err != nil {
				errs <- err
				return
			}
			b, err := got.Data()
			if err == nil && !bytes.Equal(b, data) {
				err = errors.New("chunk data differs")
			}
			errs <- err
		})
	}
	close(start)
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Errorf("GetChunk: %v", err)
		}
	}
	if n := hits.Load(); n != 1 {
		t.Errorf("concurrent GetChunk fetched %d times, want 1", n)
	}
}

// TestWithin trims an index made from a partition (image plus padding) to
// the image, as the dm-verity device of the running /usr holds only that.
func TestWithin(t *testing.T) {
	dir := t.TempDir()
	rng := rand.New(rand.NewPCG(3, 4))
	image := random(rng, 1<<20)
	write(t, filepath.Join(dir, "partition"), string(append(append([]byte{}, image...), random(rng, 512<<10)...)))
	write(t, filepath.Join(dir, "device"), string(image))
	idx, _, err := desync.IndexFromFile(context.Background(), filepath.Join(dir, "partition"), 2, chunkers.DefaultChunkingSettings(), desync.NullProgressBar{})
	if err != nil {
		t.Fatal(err)
	}
	trimmed, err := within(idx, filepath.Join(dir, "device"))
	if err != nil || len(trimmed.Chunks) == 0 || len(trimmed.Chunks) >= len(idx.Chunks) {
		t.Fatalf("within: %d of %d chunks (%v)", len(trimmed.Chunks), len(idx.Chunks), err)
	}
	last := trimmed.Chunks[len(trimmed.Chunks)-1]
	if last.Start+last.Size > uint64(len(image)) {
		t.Errorf("a chunk ends at %d, past the image's %d bytes", last.Start+last.Size, len(image))
	}
}

func TestJobSignals(t *testing.T) {
	job := dbus.ObjectPath("/org/freedesktop/sysupdate1/job/_7")
	removed := &dbus.Signal{Name: managerIface + ".JobRemoved", Body: []any{uint64(7), job, int32(-5)}}
	if status, ok := jobRemoved(removed, job); !ok || status != -5 {
		t.Errorf("jobRemoved = %d, %v", status, ok)
	}
	if _, ok := jobRemoved(removed, "/org/freedesktop/sysupdate1/job/_8"); ok {
		t.Error("jobRemoved matched another job")
	}
	if got := describeStatus(-5); got != "input/output error" {
		t.Errorf("describeStatus(-5) = %q", got)
	}
	changed := &dbus.Signal{Path: job, Name: "org.freedesktop.DBus.Properties.PropertiesChanged",
		Body: []any{jobIface, map[string]dbus.Variant{"Progress": dbus.MakeVariant(uint32(42))}, []string{}}}
	if p, ok := jobProgress(changed, job); !ok || p != 42 {
		t.Errorf("jobProgress = %d, %v", p, ok)
	}
}

func write(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestVerifySignature(t *testing.T) {
	entity, err := openpgp.NewEntity("fdms test", "", "", nil)
	if err != nil {
		t.Fatal(err)
	}
	var pub bytes.Buffer
	if err := entity.Serialize(&pub); err != nil {
		t.Fatal(err)
	}
	keyring := filepath.Join(t.TempDir(), "import-pubring.pgp")
	write(t, keyring, pub.String())
	sums := []byte("00  usr-x86-64_c.2_0123.raw.zst\n")

	var sig, armored bytes.Buffer
	if err := openpgp.DetachSign(&sig, entity, bytes.NewReader(sums), nil); err != nil {
		t.Fatal(err)
	}
	if err := openpgp.ArmoredDetachSign(&armored, entity, bytes.NewReader(sums), nil); err != nil {
		t.Fatal(err)
	}
	if err := verifySignature(sums, sig.Bytes(), keyring); err != nil {
		t.Errorf("binary signature: %v", err)
	}
	if err := verifySignature(sums, armored.Bytes(), keyring); err != nil {
		t.Errorf("armored signature: %v", err)
	}
	if err := verifySignature(append(sums, 'x'), sig.Bytes(), keyring); err == nil {
		t.Error("a changed listing passed")
	}
	other, _ := openpgp.NewEntity("other", "", "", nil)
	var otherSig bytes.Buffer
	_ = openpgp.DetachSign(&otherSig, other, bytes.NewReader(sums), nil)
	if err := verifySignature(sums, otherSig.Bytes(), keyring); err == nil {
		t.Error("a signature by another key passed")
	}
}
