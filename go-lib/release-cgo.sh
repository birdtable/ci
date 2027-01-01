#!/usr/bin/env bash
# release-cgo: go-release.yml's engine job, for a row with "cgo": true, before engine-command. It
# readies the row's own runner for a CGO_ENABLED=1 build and puts the reproducible flags in the
# environment of the steps after it. Its page: docs/go-release.md, "cgo rows".
#
# The row builds on its own system: TARGET's os must be RUNNER_OS's. One row alone cross-compiles:
# windows_amd64 on a Linux X64 runner, in go-lib/mingw.txt's image, where release-container.sh installs MinGW.
# linux: a C compiler is on the runner, and its glibc version is printed (the floor the row gives: a
#   binary needs a glibc as new as the one it linked against). darwin: a C compiler. windows: a MinGW
#   gcc, which is installed when the image lacks one, so the row's engine-command runs under
#   bash -euo pipefail with gcc on its PATH.
#
# In (environment): TARGET (<os>_<arch>), VERSION (the release's, read on darwin alone), RUNNER_OS (Linux, macOS or Windows), RUNNER_ARCH (X64 or
# ARM64: the target's arch, amd64 or arm64), WORKSPACE (the checkout
# of the tag's commit), the inputs GOFLAGS_IN (cgo-goflags), CFLAGS_IN (cgo-cflags, with ${WORKSPACE}
# replaced by the checkout's path; in GOFLAGS_IN, ${ENGINE_BUILD_ID} is replaced by the row's build id,
# below), LDFLAGS_IN (cgo-ldflags), LDFLAGS_DARWIN, LDFLAGS_WINDOWS, EPOCH_IN
# (source-date-epoch, empty for the commit's time: the tag's, and on a dry run the run's, main's head),
# GITHUB_ENV, and CONTAINER (the row's engine-image, empty when it builds on the runner).
# Out: CGO_ENABLED, GOFLAGS, CGO_CFLAGS, CGO_LDFLAGS, SOURCE_DATE_EPOCH and ENGINE_BUILD_ID to
# $GITHUB_ENV, and a line for each; exit 1 on a runner that is not the target's or has no C compiler.
# A windows_amd64 row built on Linux has LDFLAGS_WINDOWS in CGO_LDFLAGS_FOR_TARGET (LDFLAGS_IN before it)
# and not in CGO_LDFLAGS: engine-command may build tools for the runner first, and Linux's linker refuses
# a flag that is for Windows alone.
#
# ENGINE_BUILD_ID is the Go build id a darwin row links with, 64 hex digits; it is empty on linux and
# windows. go makes a Mach-O program's LC_UUID from a build id that is not empty. With an empty one the
# system's linker makes it, and that UUID changes with the length of the path of go's temporary folder,
# which has a random number of 9 or 10 digits in it: the same source and flags then differ now and then.
# The id is a sha256 of what the row is built from: the commit's tree, VERSION, TARGET and the flags as
# the inputs give them, with no path and no time in it. VERSION is in it because engine-command may
# write it into the program: a candidate and the release cut from the same commit then have other bytes,
# and need another LC_UUID.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/mingw.sh
. "$(dirname "${BASH_SOURCE[0]}")/mingw.sh"

refuse() { red "go-release: cgo: ${TARGET:-?}: $*"; }
case ${TARGET:-} in
linux_*) os=linux want_runner=Linux ;;
darwin_*) os=darwin want_runner=macOS ;;
windows_*) os=windows want_runner=Windows ;;
*) refuse "the target's os is not linux, darwin or windows" ;;
esac
on_linux=
if [ "$TARGET" = windows_amd64 ] && [ -n "${CONTAINER:-}" ]; then
  mingw_read
  [ "$CONTAINER" = "$mingw_image" ] || refuse "its container is $CONTAINER, not $mingw_image, the one go-lib/mingw.txt names"
  on_linux=1 want_runner=Linux
fi
[ "${RUNNER_OS:-}" = "$want_runner" ] ||
  refuse "its runner is ${RUNNER_OS:-unknown}, not $want_runner: a cgo row builds on the target's own system"
case ${TARGET#*_} in
amd64) want_arch=X64 ;;
arm64) want_arch=ARM64 ;;
*) refuse "the target's arch is not amd64 or arm64" ;;
esac
[ "${RUNNER_ARCH:-}" = "$want_arch" ] ||
  refuse "its runner is ${RUNNER_ARCH:-unknown}, not $want_arch: a cgo row builds on the target's own architecture"

# A row that builds in engine-image has its C compiler and libc there: release-container.sh checks
# and prints them inside the image, so the runner's are not read here.
if [ -z "${CONTAINER:-}" ]; then
  # The MinGW a Windows runner lacks is installed at one pinned version, so a pass and its rebuild
  # never take a newer package than the release was proved with.
  mingw_version=14.2.0
  if [ "$os" = windows ] && ! command -v gcc >/dev/null 2>&1; then
    echo "cgo: no gcc on this Windows runner: installing MinGW $mingw_version"
    command -v choco >/dev/null 2>&1 || refuse "no gcc, and no choco to install MinGW with"
    choco install mingw --version="$mingw_version" --no-progress -y 2>&1 || refuse "choco could not install MinGW $mingw_version"
    for d in /c/ProgramData/mingw64/mingw64/bin /c/ProgramData/chocolatey/bin; do
      [ ! -x "$d/gcc.exe" ] || { export PATH="$d:$PATH"; [ -z "${GITHUB_PATH:-}" ] || cygpath -w "$d" >>"$GITHUB_PATH"; break; }
    done
  fi
  command -v gcc >/dev/null 2>&1 || command -v cc >/dev/null 2>&1 || refuse "no C compiler (gcc or cc) on the runner"
  cc=gcc
  command -v gcc >/dev/null 2>&1 || cc=cc
  echo "cgo: $("$cc" --version | head -n 1)"

  if [ "$os" = linux ]; then
    glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{print $2}')
    [ -n "$glibc" ] || glibc=$(ldd --version 2>&1 | head -n 1 | grep -Eo '[0-9]+\.[0-9]+$')
    [ -n "$glibc" ] || refuse "cannot read the runner's glibc version"
    echo "cgo: $TARGET links against glibc $glibc (its floor, the runner's)"
    summary "cgo: $TARGET links against glibc $glibc"
  fi
fi

ws=${WORKSPACE:-}
[ -n "$ws" ] || refuse "no WORKSPACE"
if [ "$os" = windows ] && command -v cygpath >/dev/null 2>&1; then ws=$(cygpath -m "$ws"); fi
# shellcheck disable=SC2016
cflags=${CFLAGS_IN//'${WORKSPACE}'/$ws}
# go hands gcc native Windows paths (D:\a\...), so the map is given in both forms.
if [ "$os" = windows ] && command -v cygpath >/dev/null 2>&1; then
  # shellcheck disable=SC2016
  cflags="$cflags ${CFLAGS_IN//'${WORKSPACE}'/$(cygpath -w "${WORKSPACE:-}")}"
fi
case $os in darwin) extra=${LDFLAGS_DARWIN:-} ;; windows) extra=${LDFLAGS_WINDOWS:-} ;; *) extra= ;; esac
one_line() { printf '%s' "$1" | tr -s ' ' | sed 's/^ //; s/ $//'; } # single-spaced and trimmed
ldflags=$(one_line "${LDFLAGS_IN:-} $extra")
if [ -n "$on_linux" ]; then
  target_ldflags=$ldflags
  ldflags=$(one_line "${LDFLAGS_IN:-}")
fi

epoch=${EPOCH_IN:-}
[ -n "$epoch" ] || epoch=$(git -C "$ws" log -1 --format=%ct HEAD 2>/dev/null)
[[ $epoch =~ ^[0-9]{1,12}$ ]] || refuse "SOURCE_DATE_EPOCH '$epoch' is not seconds: source-date-epoch is empty, and the checkout has no commit"

build_id=
if [ "$os" = darwin ]; then
  [ -n "${VERSION:-}" ] || refuse "no ENGINE_BUILD_ID: no VERSION"
  tree=$(git -C "$ws" rev-parse --verify --quiet 'HEAD^{tree}') ||
    refuse "no ENGINE_BUILD_ID: the checkout has no commit to read the tree of"
  sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi; }
  build_id=$(printf '%s\n' "tree $tree" "version $VERSION" "target $TARGET" "goflags ${GOFLAGS_IN:-}" \
    "cflags ${CFLAGS_IN:-}" "ldflags $ldflags" | sha256 | awk '{print $1}')
  [[ $build_id =~ ^[0-9a-f]{64}$ ]] || refuse "no ENGINE_BUILD_ID: no sha256 of the row's inputs"
fi
# shellcheck disable=SC2016
goflags=${GOFLAGS_IN//'${ENGINE_BUILD_ID}'/$build_id}

[ -n "${GITHUB_ENV:-}" ] || refuse "no GITHUB_ENV"
vars=(CGO_ENABLED=1 "GOFLAGS=$goflags" "CGO_CFLAGS=$cflags" "CGO_LDFLAGS=$ldflags" "SOURCE_DATE_EPOCH=$epoch"
  "ENGINE_BUILD_ID=$build_id")
[ -z "$on_linux" ] || vars+=("CGO_LDFLAGS_FOR_TARGET=$target_ldflags")
for v in "${vars[@]}"; do
  [[ $v != *$'\n'* ]] || refuse "${v%%=*} holds a newline"
  printf '%s\n' "$v" >>"$GITHUB_ENV"
  echo "cgo: $v"
done
summary "cgo: $TARGET: ${vars[*]}"
