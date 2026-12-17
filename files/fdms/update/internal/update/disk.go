package update

import (
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/folbricht/desync"
	"golang.org/x/sys/unix"
)

// Inode flags (linux/fs.h), which x/sys/unix does not name.
const (
	fsNoCompFl = 0x00000400
	fsNoCowFl  = 0x00800000
)

// noCopyOnWrite makes the files later created in dir neither copy-on-write
// nor compressed (btrfs; elsewhere it does nothing). /var is btrfs with zstd
// compression: the rebuilt image would be compressed on the way in only for
// sysupdate to decompress it on the way out, and fragmented by the rebuild's
// scattered writes. It is checked by its hash anyway.
func noCopyOnWrite(dir string) {
	f, err := os.Open(dir)
	if err != nil {
		return
	}
	defer f.Close()
	fd := int(f.Fd())
	flags, err := unix.IoctlGetInt(fd, unix.FS_IOC_GETFLAGS)
	if err != nil {
		return
	}
	want := flags | fsNoCowFl | fsNoCompFl
	if want == flags {
		return
	}
	if unix.IoctlSetPointerInt(fd, unix.FS_IOC_SETFLAGS, want) != nil {
		_ = unix.IoctlSetPointerInt(fd, unix.FS_IOC_SETFLAGS, flags|fsNoCowFl)
	}
}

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
