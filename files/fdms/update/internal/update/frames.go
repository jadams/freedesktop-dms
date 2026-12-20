package update

// The chunks a delta download lacks come from the image's .raw.zst, which CI
// writes as one zstd frame per chunk of the index, followed by a seek table
// in zstd's seekable format (.github/scripts/seekable-zstd.py). For anything
// else it is an ordinary .zst: sysupdate's full download decompresses it as
// usual. Here, the frames of the missing chunks are fetched with HTTP range
// requests, neighbours merged, into a sparse local file at the same offsets,
// from which frameStore hands them to desync. desync checks every chunk
// against its ID in the index, and the index is checked against the signed
// listing, so neither the seek table nor the frames need to be trusted.

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/folbricht/desync"
	"github.com/klauspost/compress/zstd"
)

const (
	skippableMagic = 0x184D2A5E
	seekableMagic  = 0x8F92EAB1
	// maxRange caps one range request, so a slow connection still finishes
	// each within rangeTimeout.
	maxRange = 8 << 20
	// mergeGap is the most unneeded data a request may fetch to join two runs
	// of needed frames: measured on a large update, it saves 13-50% of the
	// requests (object storage counts them) for 2-4% more bytes.
	mergeGap     = 64 << 10
	rangeTimeout = 5 * time.Minute
	rangeWorkers = 8
)

// rangeClient fetches everything: a stalled server fails the request in
// rangeTimeout instead of hanging the update.
var rangeClient = &http.Client{Timeout: rangeTimeout}

// frame is one compressed frame of the .raw.zst.
type frame struct{ off, size uint64 }

// readSeekTable fetches the seek table at the end of url with one range
// request and returns the frames, which must match idx's chunks one to one.
func readSeekTable(ctx context.Context, url string, idx desync.Index) ([]frame, error) {
	n := len(idx.Chunks)
	tableLen := 8*n + 9
	want := int64(8 + tableLen)
	data, _, total, err := rangeGet(ctx, url, fmt.Sprintf("bytes=-%d", want), want)
	if err != nil {
		return nil, err
	}
	le := binary.LittleEndian
	footer := data[len(data)-9:]
	if le.Uint32(footer[5:]) != seekableMagic || le.Uint32(data) != skippableMagic || le.Uint32(data[4:]) != uint32(tableLen) {
		return nil, fmt.Errorf("%s is not a seekable .zst", url)
	}
	if int(le.Uint32(footer)) != n || footer[4] != 0 {
		return nil, fmt.Errorf("%s: its seek table does not match the index", url)
	}
	frames := make([]frame, n)
	var off uint64
	for i := range n {
		e := data[8+8*i:]
		size, plain := uint64(le.Uint32(e)), uint64(le.Uint32(e[4:]))
		if size == 0 || size > maxRange || plain != idx.Chunks[i].Size {
			return nil, fmt.Errorf("%s: frame %d does not match chunk %d", url, i, i)
		}
		frames[i] = frame{off, size}
		off += size
	}
	if uint64(total) < uint64(len(data)) || off != uint64(total)-uint64(len(data)) {
		return nil, fmt.Errorf("%s: its seek table does not match its size", url)
	}
	return frames, nil
}

// rangeGet fetches one byte range (an HTTP Range value) of expected bytes and
// returns it, its offset and the file's total size. A server that ignores
// ranges or answers with another length is an error.
func rangeGet(ctx context.Context, url, spec string, expected int64) ([]byte, int64, int64, error) {
	resp, err := doRange(ctx, url, spec)
	if err != nil {
		return nil, 0, 0, err
	}
	defer resp.Body.Close()
	start, end, total, err := contentRange(resp)
	if err != nil {
		return nil, 0, 0, fmt.Errorf("%s: %w", url, err)
	}
	if got := end - start + 1; got != expected {
		return nil, 0, 0, fmt.Errorf("%s: unexpected range length %d (want %d)", url, got, expected)
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, expected))
	if err == nil && int64(len(data)) != expected {
		err = io.ErrUnexpectedEOF
	}
	return data, start, total, err
}

func doRange(ctx context.Context, url, spec string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Range", spec)
	resp, err := rangeClient.Do(req)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusPartialContent {
		resp.Body.Close()
		if resp.StatusCode == http.StatusOK {
			return nil, fmt.Errorf("%s: the server does not support range requests", url)
		}
		return nil, fmt.Errorf("%s: %s", url, resp.Status)
	}
	return resp, nil
}

// contentRange parses "bytes <start>-<end>/<total>".
func contentRange(resp *http.Response) (start, end, total int64, err error) {
	v, ok := strings.CutPrefix(resp.Header.Get("Content-Range"), "bytes ")
	span, size, ok2 := strings.Cut(v, "/")
	first, last, ok3 := strings.Cut(span, "-")
	if !ok || !ok2 || !ok3 {
		return 0, 0, 0, errors.New("no Content-Range in the answer")
	}
	start, err1 := strconv.ParseInt(first, 10, 64)
	end, err2 := strconv.ParseInt(last, 10, 64)
	total, err3 := strconv.ParseInt(size, 10, 64)
	if err := errors.Join(err1, err2, err3); err != nil || start < 0 || end < start || end >= total {
		return 0, 0, 0, fmt.Errorf("bad Content-Range %q", v)
	}
	return start, end, total, nil
}

// span is a run of frames fetched with one request.
type span struct{ off, size uint64 }

// frameLoad lets concurrent GetChunk calls for the same uncached frame share
// one download instead of writing the same file offset at once.
type frameLoad struct {
	done chan struct{}
	err  error
}

// frameStore serves chunks from the local copy of the frames, fetching any
// frame it lacks (when a seed turns out to be invalid) on demand.
type frameStore struct {
	ctx     context.Context // the rebuild's: GetChunk's own fetches end with it
	url     string
	file    *os.File
	frames  []frame
	byID    map[desync.ChunkID]int
	dec     *zstd.Decoder
	mu      sync.Mutex
	local   map[int]bool
	loading map[int]*frameLoad
	zstd    bool          // frames are zstd frames, not plain chunks
	fetched atomic.Uint64 // compressed bytes downloaded
	onFetch func(uint64)  // progress, by compressed bytes
}

func newFrameStore(ctx context.Context, url, path string, frames []frame, idx desync.Index, compressed bool) (*frameStore, error) {
	file, err := os.OpenFile(path, os.O_RDWR|os.O_CREATE, 0o644)
	if err != nil {
		return nil, err
	}
	dec, err := zstd.NewReader(nil, zstd.WithDecoderConcurrency(0), zstd.WithDecoderMaxMemory(64<<20))
	if err != nil {
		file.Close()
		return nil, err
	}
	s := &frameStore{ctx: ctx, url: url, file: file, frames: frames, dec: dec, zstd: compressed,
		byID: map[desync.ChunkID]int{}, local: map[int]bool{}, loading: map[int]*frameLoad{}, onFetch: func(uint64) {}}
	for i, c := range idx.Chunks {
		if _, ok := s.byID[c.ID]; !ok {
			s.byID[c.ID] = i
		}
	}
	return s, nil
}

// chunk reads frame i from the local copy and checks it against id.
func (s *frameStore) chunk(id desync.ChunkID, i int) (*desync.Chunk, error) {
	f := s.frames[i]
	buf := make([]byte, f.size)
	if _, err := s.file.ReadAt(buf, int64(f.off)); err != nil {
		return nil, err
	}
	if !s.zstd {
		return desync.NewChunkWithID(id, buf, false)
	}
	data, err := s.dec.DecodeAll(buf, nil)
	if err != nil {
		return nil, err
	}
	return desync.NewChunkWithID(id, data, false)
}

// plan finds the frames of the chunks not in have, skipping those an
// interrupted run already downloaded, and merges them into spans: neighbours,
// and runs no more than mergeGap apart (the gap's frames come along). It
// returns the spans and their total size.
func (s *frameStore) plan(have map[desync.ChunkID]bool) (spans []span, size uint64) {
	var fileSize int64
	if info, err := s.file.Stat(); err == nil {
		fileSize = info.Size()
	}
	var need []int
	for id, i := range s.byID {
		if have[id] {
			continue
		}
		f := s.frames[i]
		if fileSize > 0 && f.off+f.size <= uint64(fileSize) {
			if _, err := s.chunk(id, i); err == nil {
				s.local[i] = true
				continue
			}
		}
		need = append(need, i)
	}
	slices.Sort(need)
	last := -1 // the last frame in spans
	for _, i := range need {
		f := s.frames[i]
		if last >= 0 {
			sp := &spans[len(spans)-1]
			gap := f.off - (sp.off + sp.size)
			if gap <= mergeGap && sp.size+gap+f.size <= maxRange {
				sp.size += gap + f.size
				size += gap + f.size
				for j := last + 1; j <= i; j++ { // the gap's frames come too
					s.local[j] = true
				}
				last = i
				continue
			}
		}
		spans = append(spans, span{f.off, f.size})
		size += f.size
		s.local[i] = true
		last = i
	}
	return spans, size
}

// download fetches spans in parallel into the local copy.
func (s *frameStore) download(ctx context.Context, spans []span) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	work := make(chan span)
	errs := make(chan error, rangeWorkers)
	var wg sync.WaitGroup
	for range rangeWorkers {
		wg.Go(func() {
			for sp := range work {
				if err := s.fetchSpan(ctx, sp); err != nil {
					errs <- err
					cancel()
					return
				}
			}
		})
	}
feed:
	for _, sp := range spans {
		select {
		case work <- sp:
		case <-ctx.Done():
			break feed
		}
	}
	close(work)
	wg.Wait()
	select {
	case err := <-errs:
		return err
	default:
		return ctx.Err()
	}
}

// fetchSpan downloads one span, retrying twice.
func (s *frameStore) fetchSpan(ctx context.Context, sp span) error {
	var err error
	for attempt := range 3 {
		if attempt > 0 {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(time.Duration(attempt) * time.Second):
			}
		}
		if err = s.fetchSpanOnce(ctx, sp); err == nil || ctx.Err() != nil {
			return err
		}
	}
	return err
}

func (s *frameStore) fetchSpanOnce(ctx context.Context, sp span) error {
	resp, err := doRange(ctx, s.url, fmt.Sprintf("bytes=%d-%d", sp.off, sp.off+sp.size-1))
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	start, end, _, err := contentRange(resp)
	if err != nil || uint64(start) != sp.off || uint64(end) != sp.off+sp.size-1 {
		return fmt.Errorf("%s: the server answered with another range", s.url)
	}
	w := io.NewOffsetWriter(s.file, int64(sp.off))
	n, err := io.Copy(w, &countingReader{r: io.LimitReader(resp.Body, int64(sp.size)), s: s})
	if err == nil && uint64(n) != sp.size {
		err = io.ErrUnexpectedEOF
	}
	return err
}

type countingReader struct {
	r io.Reader
	s *frameStore
}

func (c *countingReader) Read(p []byte) (int, error) {
	n, err := c.r.Read(p)
	if n > 0 {
		c.s.onFetch(c.s.fetched.Add(uint64(n)))
	}
	return n, err
}

func (s *frameStore) GetChunk(id desync.ChunkID) (*desync.Chunk, error) {
	i, ok := s.byID[id]
	if !ok {
		return nil, desync.ChunkMissing{ID: id}
	}
	if err := s.ensureLocal(i); err != nil {
		return nil, err
	}
	return s.chunk(id, i)
}

func (s *frameStore) ensureLocal(i int) error {
	s.mu.Lock()
	if s.local[i] {
		s.mu.Unlock()
		return nil
	}
	if load, ok := s.loading[i]; ok {
		s.mu.Unlock()
		<-load.done
		return load.err
	}
	load := &frameLoad{done: make(chan struct{})}
	s.loading[i] = load
	s.mu.Unlock()

	// A chunk a seed was expected to hold: fetch its frame once.
	err := s.fetchSpan(s.ctx, span(s.frames[i]))

	s.mu.Lock()
	if err == nil {
		s.local[i] = true
	}
	delete(s.loading, i)
	load.err = err
	close(load.done)
	s.mu.Unlock()
	return err
}

func (s *frameStore) HasChunk(id desync.ChunkID) (bool, error) {
	_, ok := s.byID[id]
	return ok, nil
}

func (s *frameStore) Close() error {
	s.dec.Close()
	return s.file.Close()
}

func (s *frameStore) String() string { return s.url }
