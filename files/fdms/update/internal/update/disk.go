package update

import (
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/folbricht/desync"
)

// bootedUsr finds the running /usr: the dm-verity device it is mounted from
// and the label of the partition under it. Reads through that device are
// checked by the kernel against the root hash in the signed UKI, so desync
// need not check its chunks again. "" when /usr is not on dm-verity.
func bootedUsr(partLabels string) (label, dev string) {
	dev = "/dev/mapper/usr"
	dm, err := filepath.EvalSymlinks(dev)
	if err != nil {
		return "", ""
	}
	entries, err := os.ReadDir(filepath.Join("/sys/block", filepath.Base(dm), "slaves"))
	if err != nil {
		return "", ""
	}
	var slaves []string
	for _, e := range entries {
		slaves = append(slaves, e.Name())
	}
	parts, _ := filepath.Glob(filepath.Join(partLabels, "fdms_usr_*"))
	for _, p := range parts {
		target, err := filepath.EvalSymlinks(p)
		if err == nil && slices.Contains(slaves, filepath.Base(target)) && !strings.HasPrefix(filepath.Base(p), "fdms_usr_v_") {
			return filepath.Base(p), dev
		}
	}
	return "", ""
}

// trustedSeed is a seed whose data needs no check before it is used: its
// segments' Validate does nothing.
type trustedSeed struct{ desync.Seed }

func (s *trustedSeed) GetSegment(pos, n int) desync.SeedSegment {
	return trustedSegment{s.Seed.GetSegment(pos, n)}
}

type trustedSegment struct{ desync.SeedSegment }

func (trustedSegment) Validate(*os.File) error { return nil }
