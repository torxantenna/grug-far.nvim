// Command grug-far is the binary behind grug-far's Vim script. It is built and
// started by goda.vim (https://github.com/Shougo/goda.vim).
package main

import (
	"github.com/Shougo/goda.vim/host"

	"github.com/torxantenna/grug-far.nvim/go/internal/app"
)

func main() { host.Main(app.New()) }
