#!/usr/bin/env bash
# release-container: go-release.yml's engine job, for a linux_* row while engine-image is set, and for a
# windows_amd64 cgo row built on Linux. It runs engine-command in an image named by its digest, so a row's
# two passes build with the same C toolchain and libc whatever runner image each lands on. Its page:
# docs/go-release.md, "engine-image" and "A Windows row built on Linux".
#
# The image runs on the runner's own architecture (a multi-arch digest gives each its own image).
# Inside it, as root, system-packages are installed with apt-get (actions/setup-go-lib/packages.sh);
# a cgo row then prints its C compiler and the glibc it links against, the image's; then
# engine-command runs as the runner's user, so what it writes stays the runner's. The checkout, the
# Go that setup-go installed (read only) and the module cache are mounted at their own paths, so
# paths and the cgo row's -ffile-prefix-map read as they do on the runner. HOME and GOCACHE are new
# and empty in the container; GOTOOLCHAIN is local.
#
# A windows_amd64 row's image is go-lib/mingw.txt's. The packages that file names are fetched on the runner and
# held to their sha256, and root installs them with dpkg, which asks no server and is red on a library the
# image lacks. system-packages is not read: nothing is installed by apt. engine-command then has MinGW's
# compilers as CC_FOR_TARGET and CXX_FOR_TARGET, and sets GOOS, GOARCH, CC and CXX itself on the build that
# is for Windows. What it left in engine-path is read afterwards, on the runner (mingw.sh, mingw_programs).
#
# In (environment): ENGINE_IMAGE (<name>[:<tag>]@sha256:<64 hex>), ENGINE_COMMAND, TARGET, VERSION,
# DRY_RUN, CGO (true for a cgo row), SYSTEM_PACKAGES, ENGINE_PATH (read for a windows_amd64
# row alone), WORKSPACE (the checkout), RUNNER_TEMP (go-lib's own checkout is in it), and the cgo row's
# CGO_ENABLED, GOFLAGS, CGO_CFLAGS, CGO_LDFLAGS, CGO_LDFLAGS_FOR_TARGET (a windows_amd64 row's alone),
# SOURCE_DATE_EPOCH and ENGINE_BUILD_ID (empty on linux), and any GOPROXY, GOPRIVATE, GONOPROXY, GONOSUMDB,
# GOSUMDB and GOINSECURE, which pass in as they are.
# Out: engine-command's exit status, or 1 when a windows_amd64 row's program is refused; container-id (the
# image's id as docker reports it, and the platform it runs as on this runner; for a windows_amd64 row the
# date of Debian's archive and mingw.txt's sha256 too) to $GITHUB_OUTPUT.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/mingw.sh
. "$(dirname "${BASH_SOURCE[0]}")/mingw.sh"

refuse() { red "go-release: engine-image: ${TARGET:-?}: $*"; }

image_re='^[a-z0-9]+([._-][a-z0-9]+)*(/[a-z0-9]+([._-][a-z0-9]+)*)*(:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127})?@sha256:[0-9a-f]{64}$'
[[ ${ENGINE_IMAGE:-} =~ $image_re ]] || refuse "'${ENGINE_IMAGE:-}' is not an image named by its digest"
case ${TARGET:-} in
linux_*) ;;
windows_amd64)
  mingw_read
  [ "$ENGINE_IMAGE" = "$mingw_image" ] || refuse "the image is not $mingw_image, the one go-lib/mingw.txt names"
  [ "${CGO:-}" = true ] || refuse "a Windows row builds on Linux with cgo alone"
  [ -n "${ENGINE_PATH:-}" ] || refuse "no ENGINE_PATH"
  ;;
*) refuse "a container builds a linux_* row, or windows_amd64 with cgo" ;;
esac
[ "${RUNNER_OS:-Linux}" = Linux ] || refuse "the runner is ${RUNNER_OS:-}, not Linux"
[ -n "${ENGINE_COMMAND//[[:space:]]/}" ] || refuse "engine-command is empty"
ws=${WORKSPACE:-}
[ -d "$ws" ] || refuse "no WORKSPACE"
command -v docker >/dev/null 2>&1 || refuse "no docker on the runner"
goroot=$(go env GOROOT) || refuse "go env GOROOT failed: set up Go first"
modcache=$(go env GOMODCACHE) || refuse "go env GOMODCACHE failed"
mkdir -p "$modcache"
ci=${RUNNER_TEMP:-}/birdtable-ci
[ -f "$ci/actions/setup-go-lib/packages.sh" ] || refuse "go-lib's own checkout is not in RUNNER_TEMP"

debs=
if [ "$TARGET" = windows_amd64 ]; then
  [ -z "${SYSTEM_PACKAGES//[[:space:]]/}" ] || echo "engine-image: $TARGET takes no system-packages: nothing is installed by apt"
  debs=$(mktemp -d "$RUNNER_TEMP/mingw.XXXXXX") || refuse "no temporary folder"
  mingw_download "$debs"
fi

echo "engine-image: pulling $ENGINE_IMAGE"
docker pull --quiet "$ENGINE_IMAGE" >/dev/null || refuse "docker could not pull $ENGINE_IMAGE"
id=$(docker image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$ENGINE_IMAGE") || refuse "docker cannot read $ENGINE_IMAGE's id"
[ -z "$debs" ] || id="$id, Debian's archive of $mingw_snapshot${mingw_security_snapshot:+, its security archive of $mingw_security_snapshot}, mingw.txt $mingw_sum"
echo "engine-image: $TARGET builds in $ENGINE_IMAGE ($id)"
summary "engine-image: $TARGET builds in $ENGINE_IMAGE ($id)"
[ -z "${GITHUB_OUTPUT:-}" ] || echo "container-id=$id" >>"$GITHUB_OUTPUT"

# The script the container runs as root: packages, the cgo row's compiler and libc, then the
# caller's command as the runner's user.
# shellcheck disable=SC2016
inner='
set -euo pipefail
no() { echo "::error title=go-lib::go-release: engine-image: $TARGET: $*"; exit 1; }
if [ "$TARGET" = windows_amd64 ]; then
  dpkg -i "$MINGW_DEBS"/*.deb || no "dpkg could not install go-lib/mingw.txt'"'"'s packages: read its lines above. A library the image lacks gets a line in that file"
  for cc in "$CC_FOR_TARGET" "$CXX_FOR_TARGET"; do
    said=$("$cc" -v 2>&1) || no "no $cc after the install"
    case $said in *"Thread model: posix"*) ;; *) no "$cc has not the posix thread model, which C++ threads need" ;; esac
    said=$("$cc" -E -dM -include stdio.h -x c /dev/null) || no "$cc finds no stdio.h"
    case $said in *"#define _UCRT"*) ;; *) no "$cc does not build for the UCRT" ;; esac
  done
  echo "cgo: $("$CC_FOR_TARGET" --version | head -n 1)"
else
  SUDO= RUNNER_OS_NAME=Linux bash "$BIRDTABLE_CI/actions/setup-go-lib/packages.sh"
fi
mkdir -p "$HOME" "$GOCACHE"
chown "$RUN_AS" "$HOME" "$GOCACHE"
if [ "$CGO" = true ] && [ "$TARGET" != windows_amd64 ]; then
  cc=gcc; command -v gcc >/dev/null 2>&1 || cc=cc
  command -v "$cc" >/dev/null 2>&1 || { echo "::error title=go-lib::go-release: engine-image: $TARGET: no C compiler (gcc or cc) in the image"; exit 1; }
  echo "cgo: $("$cc" --version | head -n 1)"
  glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk "{print \$2}")
  echo "cgo: $TARGET links against glibc ${glibc:-unknown} (its floor, the image'"'"'s)"
fi
command -v setpriv >/dev/null 2>&1 || { echo "::error title=go-lib::go-release: engine-image: $TARGET: no setpriv in the image, to run engine-command as the runner'"'"'s user"; exit 1; }
exec setpriv --reuid="${RUN_AS%:*}" --regid="${RUN_AS#*:}" --clear-groups bash -euo pipefail -c "$ENGINE_COMMAND"
'

envs=(-e "ENGINE_COMMAND" -e "TARGET" -e "VERSION" -e "DRY_RUN" -e "SYSTEM_PACKAGES" -e "CGO=${CGO:-false}"
  -e "BIRDTABLE_CI=$ci" -e "RUN_AS=$(id -u):$(id -g)" -e "HOME=/tmp/engine-home" -e "GOCACHE=/tmp/engine-gocache"
  -e "GOMODCACHE=$modcache" -e "GOTOOLCHAIN=local" -e "GOROOT=$goroot"
  -e "PATH=$goroot/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin")
# The cgo row's flags and the module settings, each passed only when it is set.
for v in CGO_ENABLED GOFLAGS CGO_CFLAGS CGO_LDFLAGS CGO_LDFLAGS_FOR_TARGET SOURCE_DATE_EPOCH ENGINE_BUILD_ID GOPROXY GOPRIVATE GONOPROXY GONOSUMDB GOSUMDB GOINSECURE; do
  [ -z "${!v+set}" ] || envs+=(-e "$v")
done
mounts=(-v "$ws:$ws" -v "$goroot:$goroot:ro" -v "$modcache:$modcache" -v "$ci:$ci:ro")
if [ -n "$debs" ]; then
  envs+=(-e "MINGW_DEBS=$debs" -e "CC_FOR_TARGET=x86_64-w64-mingw32ucrt-gcc" -e "CXX_FOR_TARGET=x86_64-w64-mingw32ucrt-g++")
  mounts+=(-v "$debs:$debs:ro")
fi

docker run --rm --pull never \
  "${mounts[@]}" -w "$ws" \
  "${envs[@]}" \
  "$ENGINE_IMAGE" bash -c "$inner"
status=$?
[ "$status" -eq 0 ] || echo "::error title=go-lib::go-release: engine-image: $TARGET: engine-command exited $status in $ENGINE_IMAGE"
if [ "$status" -eq 0 ] && [ -n "$debs" ]; then
  mingw_programs "$ws/$ENGINE_PATH"
  status=$failed
fi
exit "$status"
