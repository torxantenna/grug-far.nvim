// Package rg is the engine that searches and replaces with ripgrep.
package rg

import (
	"fmt"
	"os/exec"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
)

// replaceBlacklist are the flags with which the output of ripgrep is not the
// content of the file with its matches replaced.
var replaceBlacklist = []string{
	"--pre", "--pre-glob", "-z", "--search-zip", "-m", "--max-count",
	"--null-data", "--stop-on-nonmatch", "-a", "--text", "--binary", "-b",
	"--byte-offset", "--line-buffered", "-M", "--max-columns",
	"--max-columns-preview", "-0", "--null", "-o", "--only-matching", "-q",
	"--quiet", "--trim", "--vimgrep", "-c", "--count", "--count-matches",
	"--json", "--debug", "--no-ignore-messages", "--stats", "--trace",
	"--files", "--generate", "--pcre2-version", "--type-list", "-V",
	"--version", "-h", "--help",
}

var multilineFlags = []string{"--multiline", "-U", "--multiline-dotall"}

func isFlagOf(arg string, flags []string) bool {
	return slices.ContainsFunc(flags, func(f string) bool {
		return arg == f || strings.HasPrefix(arg, f+"=")
	})
}

// blockedFlagsError says which flags an operation cannot work with.
type blockedFlagsError []string

func (e blockedFlagsError) Error() string {
	return "replace cannot work with flags: " + strings.Join(e, ", ")
}

type argsOptions struct {
	extra        []string
	blacklist    []string
	forceReplace bool
	noPaths      bool
	anySearch    bool // also a search shorter than minSearchChars
}

// buildArgs returns nil when the search is too short.
func buildArgs(r *engine.Request, o argsOptions) ([]string, error) {
	in := &r.Inputs
	if !o.anySearch && len(in.Search) < max(r.Options.MinSearchChars, 1) {
		return nil, nil
	}
	var args []string
	if o.forceReplace || in.Replacement != "" {
		args = append(args, "--replace="+in.Replacement)
	}

	var blocked blockedFlagsError
	for _, f := range strings.Fields(r.Options.ExtraArgs + " " + in.Flags) {
		if isFlagOf(f, o.blacklist) {
			blocked = append(blocked, f)
		}
		args = append(args, f)
	}
	if blocked != nil {
		return nil, blocked
	}

	args = append(args, "--line-number", "--heading", "--column",
		"--max-columns=0", "--field-match-separator=:", "--block-buffered",
		"--with-filename")
	if major, err := version(r.Options.Path); err == nil && major >= 14 {
		args = append(args, "--hyperlink-format=none")
	}
	for glob := range strings.SplitSeq(in.FilesFilter, "\n") {
		glob = strings.TrimSpace(glob)
		if runtime.GOOS == "windows" {
			glob = strings.ReplaceAll(glob, `\`, "/")
		}
		if glob != "" {
			args = append(args, "--glob="+glob)
		}
	}
	args = append(args, o.extra...)
	if in.Search != "" {
		args = append(args, "--regexp="+in.Search)
		if runtime.GOOS == "windows" && strings.Contains(in.Search, "\n") {
			args = append(args, "--regexp="+strings.ReplaceAll(in.Search, "\n", "\r\n"))
		}
	}
	if !o.noPaths && len(in.Paths) > 0 {
		args = append(append(args, "--"), in.Paths...)
	}
	return args, nil
}

func hasReplace(args []string) bool {
	return slices.ContainsFunc(args, func(a string) bool {
		return strings.HasPrefix(a, "--replace=") || a == "--replace" || a == "-r"
	})
}

func stripReplace(args []string) []string {
	var out []string
	skip := false
	for _, a := range args {
		two := !skip && (a == "--replace" || a == "-r")
		if !skip && !two && !strings.HasPrefix(a, "--replace=") {
			out = append(out, a)
		}
		skip = two
	}
	return out
}

var versions sync.Map // of the path of ripgrep, to its major version

func version(path string) (int, error) {
	if v, ok := versions.Load(path); ok {
		return v.(int), nil
	}
	out, err := exec.Command(path, "--version").Output()
	if err != nil {
		return 0, err
	}
	f := strings.Fields(string(out)) // ripgrep 14.1.0 (rev ...)
	if len(f) < 2 {
		return 0, fmt.Errorf("unexpected version of ripgrep: %q", out)
	}
	major, _, _ := strings.Cut(f[1], ".")
	n, err := strconv.Atoi(major)
	if err != nil {
		return 0, fmt.Errorf("unexpected version of ripgrep: %q", out)
	}
	versions.Store(path, n)
	return n, nil
}
