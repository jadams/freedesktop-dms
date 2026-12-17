package update

import (
	"bytes"
	"context"
	"encoding/binary"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/ProtonMail/go-crypto/openpgp"
	"github.com/folbricht/desync"
	"github.com/folbricht/desync/pkg/chunkers"
	"github.com/godbus/dbus/v5"
	"github.com/klauspost/compress/zstd"
)

func TestVersionLess(t *testing.T) {
	for _, tc := range []struct {
		a, b string
		less bool
	}{
		{"c.2", "c.10", true},
		{"c.10", "c.2", false},
		{"nightly.20261216.5", "nightly.20261217.1", true},
		{"nightly.20261216.10", "nightly.20261216.9", false},
		{"1.9", "1.10", true},
		{"1.01", "1.1", false},
		{"c.2", "c.2", false},
		{"c.2", "c.2.1", true},
	} {
		if got := versionLess(tc.a, tc.b); got != tc.less {
			t.Errorf("versionLess(%q, %q) = %v, want %v", tc.a, tc.b, got, tc.less)
		}
	}
}

func TestNewest(t *testing.T) {
	sums := parseSums([]byte(`
aa  usr-x86-64_c.9_0f-1.raw.zst
bb  usr-x86-64_c.9_0f-1.erofs.caibx
cc  usr-x86-64_c.10_ab-2.raw.zst
dd *usr-x86-64_c.10_ab-2.erofs.caibx
ee  usr-x86-64_c.10_ab-2.erofs
ff  usr-arm64_c.11_cd-3.raw.zst
00  gnomeos-x86-64_c.10.efi
`))
	version, index, zst := sums.newest("x86-64")
	if version != "c.10" || index != "usr-x86-64_c.10_ab-2.erofs.caibx" || zst != "usr-x86-64_c.10_ab-2.raw.zst" {
		t.Errorf("newest = %q, %q, %q", version, index, zst)
	}
	if sums.Hashes[index] != "dd" {
		t.Errorf("hash of %s = %q", index, sums.Hashes[index])
	}
	// The newest version has no index: no delta, even though an older one has.
	sums = parseSums([]byte("aa  usr-x86-64_c.9_0f-1.raw.zst\nbb  usr-x86-64_c.9_0f-1.erofs.caibx\ncc  usr-x86-64_c.10_ab-2.raw.xz\n"))
	if version, index, zst := sums.newest("x86-64"); version != "c.10" || index != "" || zst != "" {
		t.Errorf("newest = %q, %q, %q, want c.10 without an index or .raw.zst", version, index, zst)
	}
}

func TestConfigure(t *testing.T) {
	root := t.TempDir()
	write(t, filepath.Join(root, "usr/lib/sysupdate.d", transfer), `[Transfer]
ProtectVersion=%A

[Source]
Type=url-file
Path=https://example.org/nightly/sysupdate/
MatchPattern=usr-%a_@v_@u.raw \
             usr-%a_@v_@u.raw.zst

[Target]
Type=partition
Path=/
MatchPattern=fdms_usr_@v
`)
	d := &Delta{DropinDir: filepath.Join(root, "run/sysupdate.d", transfer+".d")}
	d.configure(filepath.Join(root, "etc/fdms-delta.conf"), root)
	if d.SourceURL != "https://example.org/nightly/sysupdate/" {
		t.Errorf("from the transfer: %q", d.SourceURL)
	}
	if d.Keyring != filepath.Join(root, "usr/lib/systemd/import-pubring.pgp") {
		t.Errorf("keyring %q", d.Keyring)
	}

	// Drop-ins override the transfer (the last one wins), except ours.
	write(t, filepath.Join(root, "etc/sysupdate.d", transfer+".d", "10-local.conf"), "[Source]\nPath=http://10.0.0.1/os/sysupdate\n")
	write(t, filepath.Join(d.DropinDir, "50-fdms-delta.conf"), "[Source]\nPath=file:///var/cache/fdms-delta/v/c.2/\n")
	write(t, filepath.Join(root, "etc/systemd/import-pubring.pgp"), "key")
	d.configure(filepath.Join(root, "etc/fdms-delta.conf"), root)
	if d.SourceURL != "http://10.0.0.1/os/sysupdate/" {
		t.Errorf("from the drop-in: %q", d.SourceURL)
	}
	if d.Keyring != filepath.Join(root, "etc/systemd/import-pubring.pgp") {
		t.Errorf("keyring %q", d.Keyring)
	}

	write(t, filepath.Join(root, "etc/fdms-delta.conf"), "# test\nSOURCE_URL=\"http://cache/os/sysupdate\"\nKEYRING=/k.pgp\n")
	d.configure(filepath.Join(root, "etc/fdms-delta.conf"), root)
	if d.SourceURL != "http://cache/os/sysupdate/" || d.Keyring != "/k.pgp" {
		t.Errorf("from fdms-delta.conf: %q, %q", d.SourceURL, d.Keyring)
	}
}

// TestPrepare rebuilds a new "image" from an installed one and the frames of
// a seekable .raw.zst served over HTTP, as publish-sysupdate.sh lays them
// out. The installed version's index is published (correct, wrong or not at
// all): Prepare uses it, or indexes the partition itself.
func TestPrepare(t *testing.T) {
	for _, published := range []string{"listed", "wrong", "unlisted"} {
		t.Run(published, func(t *testing.T) { testPrepare(t, published, true) })
	}
	// A server without range requests: no delta (the full download follows).
	t.Run("no ranges", func(t *testing.T) { testPrepare(t, "listed", false) })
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

func testPrepare(t *testing.T, published string, ranges bool) {
	ctx := context.Background()
	dir := t.TempDir()
	srv := filepath.Join(dir, "srv/nightly")
	parts := filepath.Join(dir, "partlabels")
	for _, d := range []string{filepath.Join(srv, "sysupdate"), parts} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
	}

	// c.1 is installed; c.2 changes a stretch in the middle and grows.
	rng := rand.New(rand.NewPCG(1, 2))
	old := make([]byte, 6<<20)
	for i := range old {
		old[i] = byte(rng.Uint32())
	}
	changed := make([]byte, 300<<10)
	for i := range changed {
		changed[i] = byte(rng.Uint32())
	}
	next := append(append(append([]byte{}, old[:2<<20]...), changed...), old[2<<20+100<<10:]...)
	next = append(next, changed[:200<<10]...)
	write(t, filepath.Join(parts, "fdms_usr_c.1"), string(old))
	write(t, filepath.Join(parts, "fdms_usr_v_c.1"), "verity")
	write(t, filepath.Join(parts, "fdms_usr_empty"), "")

	// Publish c.2: its seekable .raw.zst, its index, SHA256SUMS.
	image := "usr-" + sysupdateArch() + "_c.2_0123-abcd.erofs"
	blob := filepath.Join(dir, image)
	write(t, blob, string(next))
	settings := chunkers.DefaultChunkingSettings()
	idx, _, err := desync.IndexFromFile(ctx, blob, 2, settings, desync.NullProgressBar{})
	if err != nil {
		t.Fatal(err)
	}
	zst := strings.TrimSuffix(image, ".erofs") + ".raw.zst"
	zstData := seekable(t, next, idx)
	// Still an ordinary .zst, for the full download.
	if dec, _ := zstd.NewReader(nil); dec != nil {
		if plain, err := dec.DecodeAll(zstData, nil); err != nil || !bytes.Equal(plain, next) {
			t.Fatalf("the seekable .raw.zst does not decompress to the image (%v)", err)
		}
		dec.Close()
	}
	write(t, filepath.Join(srv, "sysupdate", zst), string(zstData))
	var indexData bytes.Buffer
	if _, err := idx.WriteTo(&indexData); err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(srv, "sysupdate", image+".caibx"), indexData.String())
	lines := []string{
		sha256Hex(zstData) + "  " + zst,
		sha256Hex(indexData.Bytes()) + "  " + image + ".caibx",
		sha256Hex(next) + "  " + image,
	}

	// c.1, still on the server
	oldImage := "usr-" + sysupdateArch() + "_c.1_4567-ef01.erofs"
	oldBlob := filepath.Join(dir, oldImage)
	write(t, oldBlob, string(old))
	oldIdx, _, err := desync.IndexFromFile(ctx, oldBlob, 2, settings, desync.NullProgressBar{})
	if err != nil {
		t.Fatal(err)
	}
	var oldIndexData bytes.Buffer
	if _, err := oldIdx.WriteTo(&oldIndexData); err != nil {
		t.Fatal(err)
	}
	write(t, filepath.Join(srv, "sysupdate", oldImage+".caibx"), oldIndexData.String())
	switch published {
	case "listed":
		lines = append(lines, sha256Hex(oldIndexData.Bytes())+"  "+oldImage+".caibx")
	case "wrong":
		lines = append(lines, sha256Hex([]byte("other"))+"  "+oldImage+".caibx")
	}
	sums := strings.Join(lines, "\n") + "\n"
	write(t, filepath.Join(srv, "sysupdate/SHA256SUMS"), sums)
	write(t, filepath.Join(srv, "sysupdate/SHA256SUMS.gpg"), "signature")

	var frameRequests, oldIndexRequests atomic.Int64
	files := http.FileServer(http.Dir(filepath.Join(dir, "srv")))
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !ranges {
			r.Header.Del("Range")
		}
		if strings.HasSuffix(r.URL.Path, ".raw.zst") && !strings.HasPrefix(r.Header.Get("Range"), "bytes=-") {
			frameRequests.Add(1)
		}
		if strings.HasSuffix(r.URL.Path, oldImage+".caibx") {
			oldIndexRequests.Add(1)
		}
		files.ServeHTTP(w, r)
	}))
	defer server.Close()

	d := &Delta{
		Cache:      filepath.Join(dir, "cache"),
		PartLabels: parts,
		DropinDir:  filepath.Join(dir, "run/sysupdate.d", transfer+".d"),
		SourceURL:  server.URL + "/nightly/sysupdate/",
		// c.1 is "running": its seed is trusted, not checked by desync.
		booted: func(string) (string, string) { return "fdms_usr_c.1", filepath.Join(parts, "fdms_usr_c.1") },
		verify: func(s, sig []byte, _ string) error {
			if string(s) != sums || string(sig) != "signature" {
				t.Error("verify got the wrong listing")
			}
			return nil
		},
	}
	err = d.Prepare(ctx)
	if !ranges {
		if err == nil || !strings.Contains(err.Error(), "does not support range requests") || exists(d.dropin()) {
			t.Errorf("Prepare without range requests: %v", err)
		}
		return
	}
	if err != nil {
		t.Fatal(err)
	}
	vdir := filepath.Join(d.Cache, "v/c.2")
	got, err := os.ReadFile(filepath.Join(vdir, image))
	if err != nil || !bytes.Equal(got, next) {
		t.Fatalf("rebuilt image differs (%v)", err)
	}
	// One request per run of neighbouring frames that c.1 lacks (a chunk
	// that repeats is fetched once).
	have, runs, last := map[desync.ChunkID]bool{}, int64(0), -2
	for _, c := range oldIdx.Chunks {
		have[c.ID] = true
	}
	for i, c := range idx.Chunks {
		if have[c.ID] {
			continue
		}
		have[c.ID] = true
		if i != last+1 {
			runs++
		}
		last = i
	}
	if n := frameRequests.Load(); runs < 2 || n != runs {
		t.Errorf("%d range requests for frames, want %d", n, runs)
	}
	dropin, err := os.ReadFile(d.dropin())
	if err != nil || !strings.Contains(string(dropin), "Path=file://"+vdir+"/\n") ||
		!strings.Contains(string(dropin), "MatchPattern=usr-%a_@v_@u.erofs\n") {
		t.Errorf("drop-in: %q (%v)", dropin, err)
	}
	for _, f := range []string{"ready", "SHA256SUMS", "SHA256SUMS.gpg"} {
		if !exists(filepath.Join(vdir, f)) {
			t.Errorf("no %s", f)
		}
	}
	if exists(filepath.Join(vdir, "frames")) {
		t.Error("downloaded frames kept after the rebuild")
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
	wantRequests := map[string]int64{"listed": 1, "wrong": 1, "unlisted": 0}[published]
	if n := oldIndexRequests.Load(); n != wantRequests {
		t.Errorf("fetched c.1's index %d times, want %d", n, wantRequests)
	}

	// Again: the rebuilt image is reused, nothing is downloaded.
	d.Clean(false)
	if exists(d.dropin()) {
		t.Error("Clean kept the drop-in")
	}
	frameRequests.Store(0)
	if err := d.Prepare(ctx); err != nil || frameRequests.Load() != 0 || !exists(d.dropin()) {
		t.Errorf("second Prepare: %v, %d range requests", err, frameRequests.Load())
	}

	// Installed: nothing to do; Clean(true) removes the rebuilt image.
	d.Clean(true)
	if exists(vdir) || exists(d.dropin()) {
		t.Error("Clean(true) kept the image or the drop-in")
	}
	write(t, filepath.Join(parts, "fdms_usr_c.2"), string(next))
	if err := d.Prepare(ctx); err == nil || !strings.Contains(err.Error(), "c.2 is installed") {
		t.Errorf("Prepare with c.2 installed: %v", err)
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
