# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-cgo.sh, for a windows_amd64 row on Linux: with go-lib/mingw.txt's image as its container it writes the
# row's flags, the linker's for Windows in CGO_LDFLAGS_FOR_TARGET alone: Linux's linker refuses
# --no-insert-timestamp, and engine-command may build a tool for the runner. Refused: another container,
# another target on Linux, and an arm runner.
cgo_row() { # $@ NAME=value
  : >"$work/env"
  run go-lib/release-cgo.sh TARGET=windows_amd64 RUNNER_OS=Linux RUNNER_ARCH=X64 VERSION=1.2.3 WORKSPACE="$work" \
    CONTAINER="$image" 'GOFLAGS_IN=-trimpath -ldflags=-buildid=' 'CFLAGS_IN=-ffile-prefix-map=${WORKSPACE}=.' \
    LDFLAGS_IN=-v LDFLAGS_DARWIN= LDFLAGS_WINDOWS=-Wl,--no-insert-timestamp EPOCH_IN=1765000000 GITHUB_ENV="$work/env" "$@"
}
check() {
  local image want
  image=$(sed -n 's/^image //p' "$CI/go-lib/mingw.txt")
  mkdir -p "$work"
  cgo_row
  want_exit 0
  want="CGO_ENABLED=1
GOFLAGS=-trimpath -ldflags=-buildid=
CGO_CFLAGS=-ffile-prefix-map=$work=.
CGO_LDFLAGS=-v
SOURCE_DATE_EPOCH=1765000000
ENGINE_BUILD_ID=
CGO_LDFLAGS_FOR_TARGET=-v -Wl,--no-insert-timestamp"
  [ "$(cat "$work/env")" = "$want" ] || fail "the row's environment: got '$(cat "$work/env")'"
  want_not_says 'glibc'

  cgo_row CONTAINER=debian:12@sha256:0000000000000000000000000000000000000000000000000000000000000001
  want_exit 1
  want_says "windows_amd64: its container is debian:12@sha256:0000000000000000000000000000000000000000000000000000000000000001, not $image, the one go-lib/mingw.txt names"
  cgo_row CONTAINER=
  want_exit 1
  want_says 'windows_amd64: its runner is Linux, not Windows'
  cgo_row TARGET=windows_arm64 RUNNER_ARCH=ARM64
  want_exit 1
  want_says 'windows_arm64: its runner is Linux, not Windows'
  cgo_row TARGET=darwin_amd64
  want_exit 1
  want_says 'darwin_amd64: its runner is Linux, not macOS'
  cgo_row RUNNER_ARCH=ARM64
  want_exit 1
  want_says 'its runner is ARM64, not X64'
  [ ! -s "$work/env" ] || fail "a refused row wrote its environment"
}
break_file=go-lib/release-cgo.sh
break_from='  ldflags=$(one_line "${LDFLAGS_IN:-}")'
break_to='  :'
