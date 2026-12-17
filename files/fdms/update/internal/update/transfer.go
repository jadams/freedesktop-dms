package update

// sysupdate's configuration, read as systemd-sysupdate reads it: transfers
// (*.transfer) and features (*.feature) from /etc, /run, /usr/local/lib and
// /usr/lib/sysupdate.d (the first of a name wins), each with drop-ins
// (<name>.d/*.conf, ordered by file name across those directories).

import (
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
)

var configDirs = []string{"etc", "run", "usr/local/lib", "usr/lib"}

// transfer is the part of a .transfer that delta downloads need.
type transfer struct {
	Name           string // e.g. 40-gnomeos-snapd.transfer
	Features       []string
	SourcePath     string // the server, ending in /
	SourcePatterns []string
	TargetType     string // regular-file or partition
	TargetPath     string
	TargetPatterns []string
	RelativeToBoot bool
}

// unit is a parsed .transfer or .feature: section -> key -> values.
type unit map[string]map[string][]string

func (u unit) last(section, key string) string {
	v := u[section][key]
	if len(v) == 0 {
		return ""
	}
	return v[len(v)-1]
}

// parseUnit reads files in order into one unit. MatchPattern= and
// Features= are lists, which an empty assignment resets; for other keys the
// last value counts. A line ending in \ continues on the next.
func parseUnit(files []string) unit {
	u := unit{}
	for _, file := range files {
		data, err := os.ReadFile(file)
		if err != nil {
			continue
		}
		section := ""
		text := strings.ReplaceAll(string(data), "\\\n", " ")
		for line := range strings.SplitSeq(text, "\n") {
			line = strings.TrimSpace(line)
			if line == "" || line[0] == '#' || line[0] == ';' {
				continue
			}
			if strings.HasPrefix(line, "[") && strings.HasSuffix(line, "]") {
				section = line[1 : len(line)-1]
				continue
			}
			key, value, ok := strings.Cut(line, "=")
			if !ok {
				continue
			}
			key, value = strings.TrimSpace(key), strings.TrimSpace(value)
			if u[section] == nil {
				u[section] = map[string][]string{}
			}
			switch {
			case key == "MatchPattern" || key == "Features":
				if value == "" {
					u[section][key] = nil
				} else {
					u[section][key] = append(u[section][key], strings.Fields(value)...)
				}
			default:
				u[section][key] = append(u[section][key], value)
			}
		}
	}
	return u
}

// configFiles finds the files that make up the unit called name: the main
// file and its drop-ins, in the order they apply. skip is a drop-in file
// name to leave out (our own).
func configFiles(root, name, skip string) []string {
	var main string
	for _, dir := range configDirs {
		if p := filepath.Join(root, dir, "sysupdate.d", name); exists(p) {
			main = p
			break
		}
	}
	if main == "" {
		return nil
	}
	dropins := map[string]string{}
	for i := len(configDirs) - 1; i >= 0; i-- { // higher priority overrides
		confs, _ := filepath.Glob(filepath.Join(root, configDirs[i], "sysupdate.d", name+".d", "*.conf"))
		for _, c := range confs {
			if filepath.Base(c) != skip {
				dropins[filepath.Base(c)] = c
			}
		}
	}
	names := make([]string, 0, len(dropins))
	for n := range dropins {
		names = append(names, n)
	}
	slices.Sort(names)
	files := []string{main}
	for _, n := range names {
		files = append(files, dropins[n])
	}
	return files
}

// loadTransfers reads every transfer, sorted by name.
func loadTransfers(root, skipDropin string) []transfer {
	names := map[string]bool{}
	for _, dir := range configDirs {
		matches, _ := filepath.Glob(filepath.Join(root, dir, "sysupdate.d", "*.transfer"))
		for _, m := range matches {
			names[filepath.Base(m)] = true
		}
	}
	var out []transfer
	for name := range names {
		u := parseUnit(configFiles(root, name, skipDropin))
		out = append(out, transfer{
			Name:           name,
			Features:       u["Transfer"]["Features"],
			SourcePath:     strings.TrimSuffix(u.last("Source", "Path"), "/") + "/",
			SourcePatterns: u["Source"]["MatchPattern"],
			TargetType:     u.last("Target", "Type"),
			TargetPath:     u.last("Target", "Path"),
			TargetPatterns: u["Target"]["MatchPattern"],
			RelativeToBoot: u.last("Target", "PathRelativeTo") == "boot",
		})
	}
	slices.SortFunc(out, func(a, b transfer) int { return strings.Compare(a.Name, b.Name) })
	return out
}

// featureEnabled reports whether a feature is enabled (Enabled=, default no).
func featureEnabled(root, name string) bool {
	return parseBool(parseUnit(configFiles(root, name+".feature", "")).last("Feature", "Enabled"))
}

func parseBool(s string) bool {
	switch strings.ToLower(s) {
	case "1", "yes", "y", "true", "t", "on":
		return true
	}
	return false
}

// enabled reports whether sysupdate would use t: all its features enabled.
func (t transfer) enabled(root string) bool {
	for _, f := range t.Features {
		if !featureEnabled(root, f) {
			return false
		}
	}
	return true
}

// patternRegexp turns a sysupdate MatchPattern into a regular expression
// for a whole name. %a is arch; @v is version when given, otherwise
// captured; the other @ fields match what they can hold.
func patternRegexp(pattern, arch, version string) *regexp.Regexp {
	var b strings.Builder
	b.WriteString("^")
	for i := 0; i < len(pattern); i++ {
		c := pattern[i]
		if (c == '%' || c == '@') && i+1 < len(pattern) {
			i++
			switch spec := string(c) + string(pattern[i]); spec {
			case "%a":
				b.WriteString(regexp.QuoteMeta(arch))
			case "%%":
				b.WriteString("%")
			case "@@":
				b.WriteString("@")
			case "@v":
				if version != "" {
					b.WriteString(regexp.QuoteMeta(version))
				} else {
					// sysupdate allows more, but our versions never hold _ or +,
					// which keeps fdms_usr_@v from matching fdms_usr_v_<version>
					b.WriteString(`([A-Za-z0-9.~^-]+)`)
				}
			case "@u":
				b.WriteString(`[0-9a-fA-F-]+`)
			case "@l", "@d", "@a", "@m", "@s", "@h", "@g", "@r", "@f", "@t":
				b.WriteString(`[0-9A-Za-z.:+-]*?`)
			default:
				b.WriteString(regexp.QuoteMeta(spec))
			}
			continue
		}
		b.WriteString(regexp.QuoteMeta(string(c)))
	}
	b.WriteString("$")
	return regexp.MustCompile(b.String())
}

// installed is an installed copy of a transfer's target.
type installed struct {
	Path     string // a file, or a partition's /dev/disk/by-partlabel link
	Version  string
	Key      string // names its cached seed index
	Transfer transfer
}

// installedCopies lists the instances of t's target, of any version.
func (d *Delta) installedCopies(t transfer) []installed {
	var out []installed
	seen := map[string]bool{}
	add := func(path, version, key string) {
		if !seen[path] && version != "empty" {
			seen[path] = true
			out = append(out, installed{path, version, key, t})
		}
	}
	switch t.TargetType {
	case "partition":
		entries, _ := os.ReadDir(d.PartLabels)
		for _, p := range t.TargetPatterns {
			re := patternRegexp(p, sysupdateArch(), "")
			for _, e := range entries {
				if m := re.FindStringSubmatch(e.Name()); len(m) > 1 {
					add(filepath.Join(d.PartLabels, e.Name()), m[1], e.Name())
				}
			}
		}
	case "regular-file":
		dir := filepath.Join(d.Root, t.TargetPath)
		if t.RelativeToBoot {
			dir = filepath.Join(d.Boot, t.TargetPath)
		}
		for _, p := range t.TargetPatterns {
			// A pattern may name a file in a versioned directory
			// (gnomeos_@v.efi.extra.d/nvidia-modules.raw).
			first, rest, _ := strings.Cut(p, "/")
			re := patternRegexp(first, sysupdateArch(), "")
			entries, _ := os.ReadDir(dir)
			for _, e := range entries {
				m := re.FindStringSubmatch(e.Name())
				if len(m) < 2 {
					continue
				}
				path := filepath.Join(dir, e.Name(), rest)
				if info, err := os.Stat(path); err == nil && info.Mode().IsRegular() && info.Size() > 0 {
					rel, _ := filepath.Rel(d.Root, path)
					add(path, m[1], strings.ReplaceAll(rel, "/", "%"))
				}
			}
		}
	}
	return out
}

// listedIndex finds the chunk index the listing has for t at version, ""
// if none.
func (t transfer) listedIndex(sums Sums, version string) string {
	for _, p := range t.SourcePatterns {
		re := patternRegexp(strings.TrimSuffix(p, ".zst")+".caibx", sysupdateArch(), version)
		for _, n := range sums.Names {
			if re.MatchString(n) {
				return n
			}
		}
	}
	return ""
}

// listed finds the file the listing has for t at version, "" if none.
func (t transfer) listed(sums Sums, version string) (name, pattern string) {
	for _, p := range t.SourcePatterns {
		re := patternRegexp(p, sysupdateArch(), version)
		for _, n := range sums.Names {
			if re.MatchString(n) {
				return n, p
			}
		}
	}
	return "", ""
}
