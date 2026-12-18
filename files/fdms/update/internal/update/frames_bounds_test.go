package update

import (
	"bytes"
	"context"
	"encoding/binary"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/folbricht/desync"
)

func buildSeekTable(entries [][2]uint32) []byte {
	le := binary.LittleEndian
	var table []byte
	for _, e := range entries {
		table = le.AppendUint32(le.AppendUint32(table, e[0]), e[1])
	}
	table = le.AppendUint32(append(le.AppendUint32(table, uint32(len(entries))), 0), seekableMagic)
	out := le.AppendUint32(le.AppendUint32(nil, skippableMagic), uint32(len(table)))
	return append(out, table...)
}

func TestReadSeekTableRejectsBadFramesAndRanges(t *testing.T) {
	idx := desync.Index{Chunks: []desync.IndexChunk{{ID: desync.ChunkID{1}, Size: 64}}}

	cases := []struct {
		name    string
		entries [][2]uint32
		total   int64
		hdr     string
		wantErr string
	}{
		{
			name:    "zero-byte frame",
			entries: [][2]uint32{{0, 64}},
			total:   int64(len(buildSeekTable([][2]uint32{{0, 64}}))),
			wantErr: "does not match chunk",
		},
		{
			name:    "oversized frame",
			entries: [][2]uint32{{maxRange + 1, 64}},
			total:   int64(maxRange+1) + int64(len(buildSeekTable([][2]uint32{{maxRange + 1, 64}}))),
			wantErr: "does not match chunk",
		},
		{
			name:    "mismatched range length",
			entries: [][2]uint32{{32, 64}},
			hdr:     "bytes 0-999999999/1000000000",
			wantErr: "unexpected range length",
		},
		{
			name:    "negative start",
			entries: [][2]uint32{{32, 64}},
			hdr:     "bytes -1-23/100",
			wantErr: "bad Content-Range",
		},
		{
			name:    "end past total",
			entries: [][2]uint32{{32, 64}},
			hdr:     "bytes 0-25/25",
			wantErr: "bad Content-Range",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			table := buildSeekTable(tc.entries)
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				hdr := tc.hdr
				if hdr == "" {
					start := tc.total - int64(len(table))
					hdr = fmt.Sprintf("bytes %d-%d/%d", start, tc.total-1, tc.total)
				}
				w.Header().Set("Content-Range", hdr)
				w.WriteHeader(http.StatusPartialContent)
				_, _ = w.Write(table)
			}))
			defer srv.Close()

			_, err := readSeekTable(context.Background(), srv.URL+"/img.raw.zst", idx)
			if err == nil || !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("readSeekTable err = %v, want substring %q", err, tc.wantErr)
			}
		})
	}
}

func TestFetchOnceLimit(t *testing.T) {
	orig := maxFetchBytes
	maxFetchBytes = 1024
	defer func() { maxFetchBytes = orig }()

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/ok":
			_, _ = w.Write(bytes.Repeat([]byte("a"), 1024))
		case "/big":
			_, _ = w.Write(bytes.Repeat([]byte("a"), 1025))
		}
	}))
	defer srv.Close()

	got, err := fetchOnce(context.Background(), srv.URL+"/ok")
	if err != nil || len(got) != 1024 {
		t.Fatalf("fetchOnce(/ok) = %d, %v", len(got), err)
	}
	if _, err := fetchOnce(context.Background(), srv.URL+"/big"); err == nil || !strings.Contains(err.Error(), "limit") {
		t.Errorf("fetchOnce(/big) = %v, want limit error", err)
	}
}

func TestPlanEmptyFileSkipsChunkReads(t *testing.T) {
	const size = 64 << 10
	const n = 64
	f, err := os.OpenFile(filepath.Join(t.TempDir(), "frames"), os.O_RDWR|os.O_CREATE, 0o644)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()

	frames := make([]frame, n)
	byID := make(map[desync.ChunkID]int, n)
	for i := range n {
		var id desync.ChunkID
		id[0] = byte(i + 1)
		frames[i] = frame{off: uint64(i * size), size: size}
		byID[id] = i
	}
	s := &frameStore{file: f, frames: frames, byID: byID, local: map[int]bool{}}

	// Before the fix, plan() allocated n * 64 KiB (4 MiB) of chunk buffers
	// trying to ReadAt an empty file. Now it allocates only small slices/maps.
	var totalBytes uint64
	allocs := testing.AllocsPerRun(5, func() {
		clear(s.local)
		_, totalBytes = s.plan(nil)
	})
	if totalBytes != n*size {
		t.Fatalf("totalBytes = %d, want %d", totalBytes, n*size)
	}
	if allocs > 25 {
		t.Errorf("plan on empty file did %.0f allocs (expected <= 25)", allocs)
	}
}
