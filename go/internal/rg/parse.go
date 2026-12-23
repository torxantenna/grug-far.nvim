package rg

import (
	"encoding/json"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"unicode/utf8"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
	"github.com/torxantenna/grug-far.nvim/go/internal/fsutil"
)

const (
	hlPath         = "GrugFarResultsPath"
	hlMatch        = "GrugFarResultsMatch"
	hlMatchAdded   = "GrugFarResultsMatchAdded"
	hlMatchRemoved = "GrugFarResultsMatchRemoved"
	hlLongLine     = "GrugFarResultsLongLineStr"

	// separatorText is the text of the line between parts of a file.
	separatorText = " "
)

// text is a string in the output of ripgrep: {"text": ...}, or {"bytes": ...}
// in base64 when it is not valid UTF-8.
type text string

func (t *text) UnmarshalJSON(b []byte) error {
	var v struct {
		Text  *string `json:"text"`
		Bytes []byte  `json:"bytes"`
	}
	if err := json.Unmarshal(b, &v); err != nil {
		return err
	}
	if v.Text != nil {
		*t = text(*v.Text)
	} else {
		*t = text(v.Bytes)
	}
	return nil
}

type submatch struct {
	Match       text  `json:"match"`
	Replacement *text `json:"replacement"` // from ripgrep 15 on
	Start       int   `json:"start"`
	End         int   `json:"end"`
}

type event struct {
	Type string `json:"type"` // begin, match, context, end or summary
	Data struct {
		Path       text       `json:"path"`
		Lines      text       `json:"lines"`
		LineNumber int        `json:"line_number"`
		Offset     int        `json:"absolute_offset"`
		Submatches []submatch `json:"submatches"`
	} `json:"data"`
}

// position is a place in the text of a match: a line from 1, a column from 0.
type position struct{ line, col int }

type span struct{ start, end position }

func positionAt(s string, offset int) position {
	before := s[:offset]
	return position{1 + strings.Count(before, "\n"), offset - (strings.LastIndexByte(before, '\n') + 1)}
}

// parser makes result lines of the events of ripgrep.
type parser struct {
	replacing bool // the submatches have replacements
	diff      bool // show the matched lines and the replaced ones
	bufrange  *engine.BufRange
	maxLen    int
	started   bool // some file was already output
}

// file makes the lines of one file, of its events from begin to end.
func (p *parser) file(events []event) engine.Results {
	var res engine.Results
	var name string
	last := 0        // the last line output, 0 at the start of a file
	lastContext := 0 // the last line of context output
	separator := func(sign string) {
		res.Lines = append(res.Lines, engine.Line{
			Text: separatorText, Kind: engine.KindSeparator, Sign: sign, File: name,
		})
	}

	for i := range events {
		e := &events[i]
		d := &e.Data
		isLine := e.Type == "match" || e.Type == "context"
		if isLine && p.replacing && p.diff && last > 0 && last < d.LineNumber-1 {
			separator(engine.SignSeparator)
		}
		switch e.Type {
		case "begin":
			if p.started {
				res.Lines = append(res.Lines, engine.Line{})
			}
			p.started = true
			res.Files++
			last, lastContext = 0, 0
			if p.bufrange != nil {
				name = p.bufrange.File
			} else {
				name = filepath.ToSlash(filepath.Clean(string(d.Path)))
			}
			res.Lines = append(res.Lines, engine.Line{
				Text: name, Kind: engine.KindPath, File: name,
				Highlights: []engine.Highlight{{Start: 0, End: len(name), Group: hlPath}},
			})
		case "match":
			lastContext = 0
			res.Matches += len(d.Submatches)
			body := fsutil.TrimEOL(string(d.Lines))
			last = d.LineNumber + strings.Count(body, "\n")
			sign, group := engine.SignNone, hlMatch
			if p.replacing {
				sign, group = engine.SignRemoved, hlMatchRemoved
			}
			if !p.replacing || p.diff {
				spans := make([]span, 0, len(d.Submatches))
				for _, m := range d.Submatches {
					start := min(m.Start, len(body))
					spans = append(spans, span{positionAt(body, start), positionAt(body, max(start, min(m.End, len(body))))})
				}
				lines := p.lines(name, d.LineNumber, body, spans, engine.KindMatch, sign, group)
				lines[0].Counted = true
				res.Lines = append(res.Lines, lines...)
			}
			if p.replacing {
				replaced, spans := replaceIn(body, d.Submatches)
				sign, group = engine.SignChanged, hlMatch
				if p.diff {
					sign, group = engine.SignAdded, hlMatchAdded
				}
				lines := p.lines(name, d.LineNumber, replaced, spans, engine.KindMatch, sign, group)
				for i := range lines {
					lines[i].Submatches = nil
				}
				if !p.diff {
					lines[0].Counted = true
				}
				res.Lines = append(res.Lines, lines...)
			}
		case "context":
			if !p.replacing && lastContext > 0 && lastContext+1 < d.LineNumber {
				separator(engine.SignNone)
			}
			body := fsutil.TrimEOL(string(d.Lines))
			last = d.LineNumber + strings.Count(body, "\n")
			lastContext = last
			sign := engine.SignNone
			if p.replacing {
				sign = engine.SignChanged
			}
			res.Lines = append(res.Lines, p.lines(name, d.LineNumber, body, nil, engine.KindContext, sign, "")...)
		}
	}
	setWidths(res.Lines)
	return res
}

// replaceIn replaces the submatches of body, and returns where the replacements
// are.
func replaceIn(body string, submatches []submatch) (string, []span) {
	var b strings.Builder
	var offsets [][2]int
	last := 0
	for _, m := range submatches {
		start := max(last, min(m.Start, len(body)))
		b.WriteString(body[last:start])
		from := b.Len()
		if m.Replacement != nil {
			b.WriteString(string(*m.Replacement))
		}
		offsets = append(offsets, [2]int{from, b.Len()})
		last = max(start, min(m.End, len(body)))
	}
	b.WriteString(body[last:])
	s := b.String()
	spans := make([]span, len(offsets))
	for i, o := range offsets {
		spans[i] = span{positionAt(s, o[0]), positionAt(s, o[1])}
	}
	return s, spans
}

// lines makes the lines of body, the text at lnum in the file.
func (p *parser) lines(name string, lnum int, body string, spans []span, kind, sign, group string) []engine.Line {
	texts := strings.Split(body, "\n")
	first, lastLine := lnum, lnum+len(texts)-1
	col, endCol, shift := 0, 0, 0
	if kind == engine.KindMatch {
		col, endCol = 1, len(texts[len(texts)-1])+1
		if len(spans) > 0 {
			s := spans[0]
			col, endCol = s.start.col+1, s.end.col+1
			first, lastLine = lnum+s.start.line-1, lnum+s.end.line-1
		}
	}
	rowShift := 0
	if p.bufrange != nil {
		rowShift = p.bufrange.StartRow - 1
		if lnum == 1 {
			// The range may start in the middle of a line of the buffer.
			shift = p.bufrange.StartCol
		}
	}

	out := make([]engine.Line, 0, len(texts))
	for i, t := range texts {
		if fsutil.EOL(body) == "\r\n" || runtime.GOOS == "windows" {
			t = strings.TrimSuffix(t, "\r")
		}
		s := 0
		if i == 0 {
			s = shift
		}
		l := engine.Line{
			Kind: kind, Sign: sign, File: name, Lnum: lnum + i + rowShift,
			StartLnum: first + rowShift, EndLnum: lastLine + rowShift,
		}
		if kind == engine.KindMatch {
			l.Col, l.EndCol = col+s, endCol+s
			for _, sp := range spans {
				if sp.start.line > i+1 || sp.end.line < i+1 {
					continue
				}
				from, to := 0, len(t)
				if sp.start.line == i+1 {
					from = min(sp.start.col, len(t))
				}
				if sp.end.line == i+1 {
					to = min(sp.end.col, len(t))
				}
				l.Highlights = append(l.Highlights, engine.Highlight{Start: from, End: to, Group: group})
				l.Submatches = append(l.Submatches, engine.Span{Col: from + 1 + s, EndCol: to + 1 + s})
			}
		}
		p.setText(&l, t)
		out = append(out, l)
	}
	return out
}

// setText sets the text of a line, trimmed to the longest one allowed.
func (p *parser) setText(l *engine.Line, t string) {
	if !utf8.ValidString(t) {
		l.ReadOnly = true
	}
	if p.maxLen < 0 || len(t) <= p.maxLen {
		l.Text = t
		return
	}
	cut := p.maxLen
	for cut > 0 && !utf8.RuneStart(t[cut]) {
		cut--
	}
	l.ReadOnly = true
	l.Text = t[:cut] + " ... (very long line, trimmed to " + strconv.Itoa(p.maxLen) + " chars)"
	var hls []engine.Highlight
	for _, h := range l.Highlights {
		if h.Start < cut {
			h.End = min(h.End, cut)
			hls = append(hls, h)
		}
	}
	l.Highlights = append(hls, engine.Highlight{Start: cut, End: len(l.Text), Group: hlLongLine})
}

func setWidths(lines []engine.Line) {
	lnum, col := 0, 0
	for _, l := range lines {
		lnum, col = max(lnum, l.Lnum), max(col, l.Col)
	}
	lw, cw := len(strconv.Itoa(lnum)), 0
	if col > 0 {
		cw = len(strconv.Itoa(col))
	}
	for i := range lines {
		lines[i].LnumWidth, lines[i].ColWidth = lw, cw
	}
}

// replaceContents replaces the matches in the content of a file.
func replaceContents(contents string, events []event) string {
	var b strings.Builder
	last := 0
	for _, e := range events {
		if e.Type != "match" {
			continue
		}
		for _, m := range e.Data.Submatches {
			start, end := e.Data.Offset+m.Start, e.Data.Offset+m.End
			if start < last || end > len(contents) || m.Replacement == nil {
				continue
			}
			b.WriteString(contents[last:start])
			b.WriteString(string(*m.Replacement))
			last = end
		}
	}
	b.WriteString(contents[last:])
	return b.String()
}
