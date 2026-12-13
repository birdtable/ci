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

  # No gcc anywhere: MinGW is installed at the one pinned version, and its folder goes on PATH.
  mkdir -p "$work/choco/bin"
  stub_cmd choco 'echo "choco $*" >>"$CHOCO_LOG"; mkdir -p "$MINGW_INSTALLED"; printf "#!/bin/sh\necho gcc 14.2.0\n" >"$MINGW_INSTALLED/gcc.exe"; chmod +x "$MINGW_INSTALLED/gcc.exe"'
  : >"$out_dir/env"
  : >"$out_dir/path"
  : >"$out_dir/choco"
  run actions/setup-go-lib/cgo.sh CGO=true RUNNER_OS_NAME=Windows RUNNER_ARCH_NAME=X64 GCC=gcc.exe "MINGW_DIRS=$work/nowhere" "MINGW_INSTALLED=$work/choco/bin" "CHOCO_LOG=$out_dir/choco" "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 0
  grep -qxF "choco install mingw --version=14.2.0 --no-progress -y" "$out_dir/choco" || fail "MinGW was not installed at the pinned version: $(cat "$out_dir/choco")"
  grep -qxF "$work/choco/bin" "$out_dir/path" || fail "the installed MinGW folder is not on PATH"

  # Windows on Arm: red with the one line, before CGO_ENABLED is set or anything is installed.
  : >"$out_dir/env"
  : >"$out_dir/choco"
  run actions/setup-go-lib/cgo.sh CGO=true RUNNER_OS_NAME=Windows RUNNER_ARCH_NAME=ARM64 "CHOCO_LOG=$out_dir/choco" "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 1
  want_says "Windows arm64 runner, and MinGW has no arm64 build here"
  [ ! -s "$out_dir/env" ] || fail "arm64 set CGO_ENABLED"
  [ ! -s "$out_dir/choco" ] || fail "arm64 ran choco"

  run actions/setup-go-lib/cgo.sh CGO=yes RUNNER_OS_NAME=Linux "GITHUB_ENV=$out_dir/env" "GITHUB_PATH=$out_dir/path"
  want_exit 1
  want_says 'cgo is yes, not true or false'
}
