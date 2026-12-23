# The editors of the end-to-end tests are $GODA_VIM and $GODA_NVIM, or "vim"
# and "nvim". Use run=... to run some of them, such as run=TestSyncAll/nvim

run ?= .

.PHONY: test test-unit test-e2e lint

test: test-unit test-e2e

test-unit:
	cd go && go test -race ./internal/...

test-e2e:
	cd go && go test ./e2e -count=1 -parallel 6 -run '$(run)'

lint:
	cd go && test -z "$$(gofmt -l . | tee /dev/stderr)"
	cd go && go vet ./...
