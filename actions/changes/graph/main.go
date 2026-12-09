// Command graph reads one Go module's import graph for the changes action.
//
// Usage:
//
//	graph <module dir> [<package dir>...]
//
// It runs `go list -deps -test -json ./...` in the module directory once for each system, and prints
// the union, one record a line, with tab-separated fields and every path relative to the module
// directory ("." for the module root). go list keeps only the files that build for its GOOS, GOARCH
// and cgo setting, so one system alone would miss an importer that lives in a _windows.go file or
// behind a build line. The systems are GRAPH_SYSTEMS (goos/goarch, comma-separated), or by default
// linux/amd64, windows/amd64 and darwin/arm64; each is read with cgo on and with cgo off.
//
//	P <dir> <import path>   every package of the module
//	E <dir> <file>          a file that package embeds, in its build or its tests
//	R <dir>                 each package reached from the named package dirs: the package itself and every
//	                        package of the module that imports it, directly or not, tests included
//
// A named dir that holds no package of the module is printed as `G <dir>` (gone), and the caller runs
// everything. Any error exits non-zero: the caller never reads a partial graph.
package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
)

type pkg struct {
	ImportPath      string
	Dir             string
	ForTest         string
	Standard        bool
	Module          *struct{ Path string }
	Imports         []string
	EmbedFiles      []string
	TestEmbedFiles  []string
	XTestEmbedFiles []string
}

func main() {
	if err := run(os.Args[1:], os.Stdout); err != nil {
		fmt.Fprintln(os.Stderr, "graph:", err)
		os.Exit(1)
	}
}

func run(args []string, w io.Writer) error {
	if len(args) < 1 {
		return errors.New("usage: graph <module dir> [<package dir>...]")
	}
	modDir, err := filepath.Abs(args[0])
	if err != nil {
		return err
	}
	// The real path, so the Dir fields go list prints (which resolve links) are under it.
	if modDir, err = filepath.EvalSymlinks(modDir); err != nil {
		return err
	}
	modPath, err := goOut(modDir, nil, "list", "-m")
	if err != nil {
		return err
	}
	modPath = strings.TrimSpace(modPath)
	systems, err := systemsFrom(os.Getenv("GRAPH_SYSTEMS"))
	if err != nil {
		return err
	}

	dirOf := map[string]string{}    // import path -> dir, for the module's packages
	edges := map[string][]string{}  // imported -> importers (both in the module)
	embeds := map[string][]string{} // dir -> embedded files
	type variant struct {
		owner   string
		imports []string
	}
	var variants []variant

	for _, sys := range systems {
		for _, cgo := range []string{"1", "0"} {
			raw, err := goOut(modDir, []string{"GOOS=" + sys.goos, "GOARCH=" + sys.goarch, "CGO_ENABLED=" + cgo},
				"list", "-deps", "-test", "-json", "./...")
			if err != nil {
				return err
			}
			dec := json.NewDecoder(strings.NewReader(raw))
			for {
				var p pkg
				if err := dec.Decode(&p); err == io.EOF {
					break
				} else if err != nil {
					return fmt.Errorf("go list output: %w", err)
				}
				if p.Standard || p.Module == nil || p.Module.Path != modPath {
					continue
				}
				owner := p.ForTest
				if owner == "" {
					owner = strip(p.ImportPath)
				}
				if strings.HasSuffix(p.ImportPath, ".test") {
					continue // the generated test main
				}
				rel, err := filepath.Rel(modDir, p.Dir)
				if err != nil || strings.HasPrefix(rel, "..") {
					return fmt.Errorf("%s is outside the module (%s)", p.ImportPath, p.Dir)
				}
				rel = filepath.ToSlash(rel)
				if p.ForTest == "" && !strings.Contains(p.ImportPath, " [") {
					dirOf[p.ImportPath] = rel
				}
				for _, list := range [][]string{p.EmbedFiles, p.TestEmbedFiles, p.XTestEmbedFiles} {
					for _, f := range list {
						embeds[rel] = append(embeds[rel], pathJoin(rel, f))
					}
				}
				variants = append(variants, variant{owner, p.Imports})
			}
		}
	}
	for _, v := range variants {
		if _, ok := dirOf[v.owner]; !ok {
			continue
		}
		for _, imp := range v.imports {
			imp = strip(imp)
			if _, ok := dirOf[imp]; ok && imp != v.owner {
				edges[imp] = append(edges[imp], v.owner)
			}
		}
	}

	out := bufio.NewWriter(w)
	defer out.Flush()
	byDir := map[string]string{}
	paths := make([]string, 0, len(dirOf))
	for ip, d := range dirOf {
		byDir[d] = ip
		paths = append(paths, ip)
	}
	sort.Strings(paths)
	for _, ip := range paths {
		fmt.Fprintf(out, "P\t%s\t%s\n", dirOf[ip], ip)
	}
	dirs := make([]string, 0, len(embeds))
	for d := range embeds {
		dirs = append(dirs, d)
	}
	sort.Strings(dirs)
	for _, d := range dirs {
		seen := map[string]bool{}
		sort.Strings(embeds[d])
		for _, f := range embeds[d] {
			if !seen[f] {
				seen[f] = true
				fmt.Fprintf(out, "E\t%s\t%s\n", d, f)
			}
		}
	}

	reached := map[string]bool{}
	var queue []string
	for _, d := range args[1:] {
		d = filepath.ToSlash(filepath.Clean(d))
		ip, ok := byDir[d]
		if !ok {
			fmt.Fprintf(out, "G\t%s\n", d)
			continue
		}
		if !reached[ip] {
			reached[ip] = true
			queue = append(queue, ip)
		}
	}
	for len(queue) > 0 {
		ip := queue[0]
		queue = queue[1:]
		for _, up := range edges[ip] {
			if !reached[up] {
				reached[up] = true
				queue = append(queue, up)
			}
		}
	}
	var rs []string
	for ip := range reached {
		rs = append(rs, dirOf[ip])
	}
	sort.Strings(rs)
	for _, d := range rs {
		fmt.Fprintf(out, "R\t%s\n", d)
	}
	return nil
}

// strip drops a test variant's " [x.test]" suffix.
func strip(ip string) string {
	if i := strings.Index(ip, " ["); i >= 0 {
		return ip[:i]
	}
	return ip
}

func pathJoin(dir, f string) string {
	if dir == "." {
		return f
	}
	return dir + "/" + f
}

type system struct{ goos, goarch string }

// systemsFrom reads "goos/goarch,goos/goarch"; empty means the three systems a run tests by default.
func systemsFrom(v string) ([]system, error) {
	if strings.TrimSpace(v) == "" {
		v = "linux/amd64,windows/amd64,darwin/arm64"
	}
	var out []system
	seen := map[system]bool{}
	for _, f := range strings.Split(v, ",") {
		goos, goarch, ok := strings.Cut(strings.TrimSpace(f), "/")
		if !ok || goos == "" || goarch == "" || strings.ContainsAny(goos+goarch, "/ =") {
			return nil, fmt.Errorf("GRAPH_SYSTEMS: %q is not goos/goarch", f)
		}
		s := system{goos, goarch}
		if !seen[s] {
			seen[s] = true
			out = append(out, s)
		}
	}
	return out, nil
}

func goOut(dir string, env []string, args ...string) (string, error) {
	cmd := exec.Command("go", args...)
	cmd.Dir = dir
	cmd.Env = append(append(os.Environ(), "GOWORK=off", "GOFLAGS=-mod=readonly"), env...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	if err := cmd.Run(); err != nil {
		return "", fmt.Errorf("go %s: %v: %s", strings.Join(args, " "), err, strings.TrimSpace(stderr.String()))
	}
	return stdout.String(), nil
}
