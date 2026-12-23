// Package engine holds what is common to all search engines: the requests the
// editor sends, the results it gets back, and the interface an engine has.
package engine

import "context"

// Status is how an operation ended.
type Status string

const (
	Success Status = "success"
	Failure Status = "error"
	// Declined is an operation that did not run, for the reason in Message.
	Declined Status = ""
)

// Options are the options an engine needs.
type Options struct {
	Path            string `json:"path"`
	ExtraArgs       string `json:"extraArgs"`
	ShowReplaceDiff bool   `json:"showReplaceDiff"`
	MinSearchChars  int    `json:"minSearchChars"`
	// MaxMatches ends a search that finds more. 0 is no limit.
	MaxMatches int `json:"maxSearchMatches"`
	// MaxLineLength trims longer lines of the results. -1 is no limit.
	MaxLineLength int `json:"maxLineLength"`
	MaxWorkers    int `json:"maxWorkers"`
}

// Inputs are the values of the input fields. Paths are already split, with
// "~", variables and path providers expanded by the editor.
type Inputs struct {
	Search      string   `json:"search"`
	Replacement string   `json:"replacement"`
	FilesFilter string   `json:"filesFilter"`
	Flags       string   `json:"flags"`
	Paths       []string `json:"paths"`
}

// BufRange is a part of a buffer to work in, instead of files. Rows count from
// 1 and columns from 0.
type BufRange struct {
	File     string   `json:"file"`
	Lines    []string `json:"lines"`
	EOL      string   `json:"eol"`
	StartRow int      `json:"start_row"`
	StartCol int      `json:"start_col"`
}

// Request is a search, replace or sync.
type Request struct {
	Cwd      string    `json:"cwd"`
	Inputs   Inputs    `json:"inputs"`
	Options  Options   `json:"options"`
	BufRange *BufRange `json:"bufrange"`
	// Script says that Replacement is a script to evaluate for each match.
	Script bool `json:"script"`
	// HasEditHook says that the user wants to know of a file before it is
	// written to.
	HasEditHook bool `json:"has_edit_hook"`
}

// Kinds of a result Line.
const (
	KindText      = ""
	KindPath      = "path"
	KindMatch     = "match"
	KindContext   = "context"
	KindSeparator = "separator"
)

// Signs of a result Line.
const (
	SignNone      = ""
	SignRemoved   = "removed"
	SignAdded     = "added"
	SignChanged   = "changed"
	SignSeparator = "separator"
)

// Highlight is a highlighted byte range of a line: columns count from 0 and End
// is exclusive.
type Highlight struct {
	Start int    `json:"start"`
	End   int    `json:"end"`
	Group string `json:"group"`
}

// Span is a byte range of a line: columns count from 1 and End is exclusive.
type Span struct {
	Col    int `json:"col"`
	EndCol int `json:"end_col"`
}

// Line is a line of the results.
type Line struct {
	Text       string      `json:"text"`
	Kind       string      `json:"kind"`
	Sign       string      `json:"sign,omitempty"`
	Highlights []Highlight `json:"highlights,omitempty"`

	File string `json:"filename,omitempty"`
	// Lnum is 0 for the line of the path of the file.
	Lnum int `json:"lnum,omitempty"`
	// Col is 0 when there is none (a line of context).
	Col       int `json:"col,omitempty"`
	EndCol    int `json:"end_col,omitempty"`
	StartLnum int `json:"start_lnum,omitempty"`
	EndLnum   int `json:"end_lnum,omitempty"`
	// Submatches are the matches in this line of the file.
	Submatches []Span `json:"submatches,omitempty"`
	// Counted is set for the lines that get a match number.
	Counted bool `json:"counted,omitempty"`
	// ReadOnly is set for a line whose text is not all of that in the file
	// (it was trimmed, or is not valid UTF-8): writing it back would damage
	// the file.
	ReadOnly bool `json:"readonly,omitempty"`
	// LnumWidth and ColWidth are the widths of the widest numbers of the file.
	LnumWidth int `json:"lnum_width,omitempty"`
	ColWidth  int `json:"col_width,omitempty"`
}

// Results are some lines of the results.
type Results struct {
	Lines   []Line
	Files   int
	Matches int
}

// ChangedLine is a line to write into a file.
type ChangedLine struct {
	Lnum int    `json:"lnum"`
	Text string `json:"text"`
}

// ChangedFile is a file with lines to write into it.
type ChangedFile struct {
	File  string        `json:"filename"`
	Lines []ChangedLine `json:"lines"`
}

// Outcome is how an operation ended.
type Outcome struct {
	Status Status
	// Error is the error, or the warnings of an operation that succeeded.
	Error string
	// Message is shown in the results header.
	Message string
}

// Editor is what an engine asks of the editor.
type Editor interface {
	// Eval evaluates the replacement script for each match.
	Eval(ctx context.Context, script string, matches []string) ([]string, error)
	// BeforeEdit runs the hook of the user, and returns when it is done.
	BeforeEdit(ctx context.Context, file string, isRange bool) error
	// WriteRange replaces the text of the buffer range of the request.
	WriteRange(ctx context.Context, lines []string) error
}

// Progress is told what a replace or sync is doing.
type Progress interface {
	Total(n int)
	Done(n int)
	Message(msg string)
}

// Engine searches and replaces. Every method blocks until it is done, and stops
// early when ctx ends.
type Engine interface {
	Search(ctx context.Context, r *Request, ed Editor, onArgs func([]string), emit func(Results)) Outcome
	Replace(ctx context.Context, r *Request, ed Editor, p Progress) Outcome
	Sync(ctx context.Context, r *Request, files []ChangedFile, ed Editor, p Progress) Outcome
}
