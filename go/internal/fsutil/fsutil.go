// Package fsutil reads and writes files without changing what was not asked for.
package fsutil

import (
	"bytes"
	"fmt"
	"os"
	"strings"
)

// Overwrite replaces the content of an existing file. The file is written in
// place, so that its permissions, owner and links stay.
func Overwrite(path string, data []byte) (err error) {
	f, err := os.OpenFile(path, os.O_WRONLY, 0)
	if err != nil {
		return err
	}
	defer func() {
		if cerr := f.Close(); err == nil {
			err = cerr
		}
	}()
	if err := f.Truncate(0); err != nil {
		return err
	}
	_, err = f.Write(data)
	return err
}

// EOL is the line ending of the first line of s: "\r\n" or "\n".
func EOL(s string) string {
	if i := strings.IndexByte(s, '\n'); i > 0 && s[i-1] == '\r' {
		return "\r\n"
	}
	return "\n"
}

// TrimEOL removes one line ending from the end of s.
func TrimEOL(s string) string {
	if t, ok := strings.CutSuffix(s, "\n"); ok {
		return strings.TrimSuffix(t, "\r")
	}
	return s
}

var utf8BOM = []byte("\xef\xbb\xbf")

// IsUTF16 says whether data starts with the byte order mark of UTF-16.
func IsUTF16(data []byte) bool {
	return bytes.HasPrefix(data, []byte("\xff\xfe")) || bytes.HasPrefix(data, []byte("\xfe\xff"))
}

// KeepShape gives after the byte order mark that before has, and removes the
// last line ending when before has none: ripgrep drops the one and adds the
// other.
func KeepShape(before, after []byte) []byte {
	if len(after) > 0 && !bytes.HasSuffix(before, []byte("\n")) {
		after = bytes.TrimSuffix(after, []byte("\n"))
	}
	if bytes.HasPrefix(before, utf8BOM) && !bytes.HasPrefix(after, utf8BOM) {
		after = append(bytes.Clone(utf8BOM), after...)
	}
	return after
}

// SetLines writes lines into the file at path: a map from line number, from 1,
// to its new text.
func SetLines(path string, changed map[int]string) error {
	data, err := os.ReadFile(path)
	if err != nil {
		return fmt.Errorf("Could not read: %s\n%w", path, err)
	}
	eol := EOL(string(data))
	lines := strings.Split(string(data), eol)
	for lnum, text := range changed {
		if lnum < 1 || lnum > len(lines) {
			return fmt.Errorf("File was changed externally and does not have edited row anymore: line %d in %s", lnum, path)
		}
		lines[lnum-1] = text
	}
	if err := Overwrite(path, []byte(strings.Join(lines, eol))); err != nil {
		return fmt.Errorf("Could not write: %s\n%w", path, err)
	}
	return nil
}
