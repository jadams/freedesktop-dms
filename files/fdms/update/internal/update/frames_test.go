package update

import (
	"bytes"
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"
	"time"

	"github.com/folbricht/desync"
	"github.com/klauspost/compress/zstd"
)

// TestSeekableFixture reads a .zst made by the real publishing tools, so the
// Go reader and .github/scripts/seekable-zstd.py cannot drift apart:
//
//	desync make -m 1:4:16 image.raw.caibx image.raw
//	seekable-zstd.py image.raw image.raw.caibx image.raw.zst
//
// (image.raw: about 80 KB of text, not kept). Every frame must decode to its
// chunk, checked against the chunk's ID.
func TestSeekableFixture(t *testing.T) {
	idx, err := readIndex("testdata/image.raw.caibx")
	if err != nil {
		t.Fatal(err)
	}
	zst, err := os.ReadFile("testdata/image.raw.zst")
	if err != nil {
		t.Fatal(err)
	}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.ServeContent(w, r, "image.raw.zst", time.Time{}, bytes.NewReader(zst))
	}))
	defer srv.Close()

	frames, err := readSeekTable(context.Background(), srv.URL+"/image.raw.zst", idx)
	if err != nil {
		t.Fatal(err)
	}
	if len(frames) < 2 {
		t.Fatalf("%d frames: the fixture should have several", len(frames))
	}
	dec, err := zstd.NewReader(nil)
	if err != nil {
		t.Fatal(err)
	}
	defer dec.Close()
	for i, f := range frames {
		data, err := dec.DecodeAll(zst[f.off:f.off+f.size], nil)
		if err != nil {
			t.Fatalf("frame %d: %v", i, err)
		}
		if _, err := desync.NewChunkWithID(idx.Chunks[i].ID, data, false); err != nil {
			t.Fatalf("frame %d is not chunk %d: %v", i, i, err)
		}
	}
}
