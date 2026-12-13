# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's cgo input (cgo.sh): false changes nothing; true sets CGO_ENABLED=1 for the later steps; a
# Windows runner with no gcc takes the MinGW one the image keeps, and puts its folder on PATH; a value
# that is neither true nor false is red.
break_file=actions/setup-go-lib/cgo.sh
break_from='echo "CGO_ENABLED=1" >>"$GITHUB_ENV"'
break_to='true'
check() {
  mkdir -p "$out_dir" "$work/mingw"
  stub_cmd gcc 'echo "gcc (stub) 1.0"'
  printf '#!/bin/sh\necho "gcc (mingw stub) 1.0"\n' >"$work/mingw/gcc.exe"
  chmod +x "$work/mingw/gcc.exe"

  : >"$out_dir/env"
  : >"$out_dir/path"
  run actions/setup-go-lib/cgo.sh CGO=false RUNNER_OS_NAME=Windows "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 0
  [ ! -s "$out_dir/env" ] || fail "cgo false wrote the environment"
  [ ! -s "$out_dir/path" ] || fail "cgo false wrote PATH"

  run actions/setup-go-lib/cgo.sh CGO=true RUNNER_OS_NAME=Linux "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 0
  grep -qx 'CGO_ENABLED=1' "$out_dir/env" || fail "cgo true did not set CGO_ENABLED=1"
  [ ! -s "$out_dir/path" ] || fail "cgo true on Linux put a folder on PATH"
  want_says 'cgo on'

  : >"$out_dir/env"
  run actions/setup-go-lib/cgo.sh CGO=true RUNNER_OS_NAME=Windows GCC=gcc.exe "MINGW_DIRS=$work/nowhere
$work/mingw" "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 0
  grep -qx 'CGO_ENABLED=1' "$out_dir/env" || fail "cgo true on Windows did not set CGO_ENABLED=1"
  grep -qxF "$work/mingw" "$out_dir/path" || fail "the MinGW folder is not on PATH"
  want_says 'mingw stub'

  run actions/setup-go-lib/cgo.sh CGO=yes RUNNER_OS_NAME=Linux "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 1
  want_says 'cgo is yes, not true or false'
}
