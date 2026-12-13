#!/usr/bin/env bash
# The C toolchain of a cgo build, for setup-go-lib's cgo input. Env: CGO (true or false), RUNNER_OS_NAME,
# GITHUB_ENV, GITHUB_PATH, and the optional MINGW_DIRS (folders to look for gcc in, one per line) and
# GCC (the compiler's name, gcc), RUNNER_ARCH_NAME (X64 or ARM64), MINGW_INSTALLED (the folder choco puts gcc in).
# cgo false does nothing. cgo true sets CGO_ENABLED=1 for every later step of the job, and on Windows
# puts a MinGW gcc on PATH when the image has none: a gcc the hosted image keeps is used first, and
# only a runner with none installs one.
set -euo pipefail
gcc=${GCC:-gcc}
# The one MinGW version installed, as go-release's cgo build installs it, so a cache main writes holds what a pull request reads.
mingw_version=14.2.0

case ${CGO:-false} in
false) exit 0 ;;
true) ;;
*)
  echo "::error title=setup-go-lib::cgo is $CGO, not true or false"
  exit 1
  ;;
esac

if [ "${RUNNER_OS_NAME:-}" = Windows ] && [ "${RUNNER_ARCH_NAME:-}" = ARM64 ]; then
  echo "::error title=setup-go-lib::cgo is true on a Windows arm64 runner, and MinGW has no arm64 build here: run the cgo legs on windows-latest"
  exit 1
fi

echo "CGO_ENABLED=1" >>"$GITHUB_ENV"

if [ "${RUNNER_OS_NAME:-}" = Windows ] && ! command -v "$gcc" >/dev/null 2>&1; then
  dirs=${MINGW_DIRS:-$'C:/mingw64/bin\nC:/msys64/mingw64/bin\nC:/msys64/ucrt64/bin\nC:/ProgramData/mingw64/mingw64/bin'}
  found=
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    if [ -x "$d/gcc.exe" ] || [ -x "$d/gcc" ]; then
      found=$d
      break
    fi
  done <<<"$dirs"
  if [ -z "$found" ]; then
    echo "setup-go-lib: no gcc on this Windows image, installing MinGW"
    choco install mingw --version="$mingw_version" --no-progress -y
    found=${MINGW_INSTALLED:-C:/ProgramData/mingw64/mingw64/bin}
    if ! [ -x "$found/gcc.exe" ]; then
      echo "::error title=setup-go-lib::cgo is true and no MinGW gcc is on this runner after the install"
      exit 1
    fi
  fi
  echo "setup-go-lib: gcc from $found"
  echo "$found" >>"$GITHUB_PATH"
  PATH="$found:$PATH"
fi

if ! command -v "$gcc" >/dev/null 2>&1; then
  echo "::error title=setup-go-lib::cgo is true and this runner has no C compiler"
  exit 1
fi
echo "setup-go-lib: cgo on, $("$gcc" --version | head -n 1)"
