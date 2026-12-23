# Contributing

The Vim script in `plugin/` and `autoload/` is the UI, and the Go program in `go/` searches and edits
files. They talk through [goda.vim](https://github.com/Shougo/goda.vim). When the calls between them change,
increase the version in both `autoload/grug_far/rpc.vim` and `go/internal/app/app.go`.

The two editors differ in how text is shown around the lines of a buffer: that is in
`autoload/grug_far/mark/vim.vim` and `autoload/grug_far/mark/nvim.vim`.

## Testing

You need Go 1.26 or later, ripgrep, and for the end-to-end tests `tmux`, Vim and Neovim.

```bash
make test
```

The end-to-end tests type keys in a real editor in a terminal, and look at the screen and the files. A test
is skipped when its editor or `tmux` is not there. To choose the editors, set `GODA_VIM` and `GODA_NVIM`:

```bash
GODA_NVIM=/path/to/nvim make test
```

To run one test, in one editor:

```bash
make test-e2e run=TestSyncAll/nvim
```

## Checks

```bash
make lint
```

A GitHub action runs the checks and the tests on pull requests to main.
