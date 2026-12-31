#!/usr/bin/env bash
# engine-check: a linux_* engine target, or windows_amd64 with cgo, built once, as go-release.yml's engine job
# builds it in a container, for a caller's extra-check task to run before there is a tag. It runs release-cgo.sh and
# release-container.sh, the release's own two scripts, and holds no build step of its own. Its page:
# docs/go-release.md, "An engine check before the tag".
#
# release-cgo.sh hands a cgo row's flags on in GITHUB_ENV, which only the steps after it see. A task is
# one step, so here that file is one of this script's own, read back into the environment.
#
# In (environment): TARGET (linux_<arch>, a cgo one the runner's own; or windows_amd64, with CGO true on an X64
# runner, which builds in go-lib/mingw.txt's image whatever ENGINE_IMAGE says) and ENGINE_COMMAND, both required; and
# go-release's settings, under the names its engine job gives the two scripts: CGO (true or false, the
# row's cgo; false when unset), ENGINE_IMAGE (engine-image), SYSTEM_PACKAGES (system-packages),
# GOFLAGS_IN (cgo-goflags), CFLAGS_IN (cgo-cflags), LDFLAGS_IN (cgo-ldflags), LDFLAGS_WINDOWS
# (cgo-ldflags-windows), ENGINE_PATH (engine-path) and EPOCH_IN (source-date-epoch). One that is not set has
# the default go-release.yml gives its input, read from the file with yq; one set empty is empty. VERSION,
# when set, loses its leading v, as a tag does; unset, it is a dry run's, 0.0.0-dry.<the commit's first 7>. GITHUB_WORKSPACE, RUNNER_OS, RUNNER_ARCH and
# RUNNER_TEMP are the runner's; go-lib's checkout is $RUNNER_TEMP/birdtable-ci.
# Out: engine-command's exit status, and what it wrote; exit 1 on a setting this or either script refuses.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=go-lib/lib.sh
. "$here/lib.sh"
# shellcheck source=go-lib/mingw.sh
. "$here/mingw.sh"

refuse() { red "engine-check: ${TARGET:-?}: $*"; }

case ${TARGET:-} in
linux_*) ;;
windows_amd64)
  [ "${CGO:-false}" = true ] || refuse "only with CGO true is a Windows target built on Linux: the release builds one without it on its row's own runner"
  mingw_read
  ENGINE_IMAGE=$mingw_image
  ;;
'') refuse "no TARGET: name the engine target, such as linux_arm64" ;;
*) refuse "only a linux_* target, or windows_amd64 with cgo, builds in a container: the release builds any other on its own runner, which this check does not do" ;;
esac
: "${ENGINE_COMMAND:=}" "${CGO:=false}"
[ -n "${ENGINE_COMMAND//[[:space:]]/}" ] || refuse "no ENGINE_COMMAND: give the command go-release's engine-command names"
case $CGO in true | false) ;; *) refuse "CGO is '$CGO', not true or false" ;; esac
WORKSPACE=${GITHUB_WORKSPACE:-}
[ -d "$WORKSPACE" ] || refuse "no GITHUB_WORKSPACE: this runs in a job's checkout"

# default_of gives a setting that is not set the default of go-release.yml's input, so this check and
# the release cannot part.
default_of() { # $1 variable, $2 input
  local value
  [ -z "${!1+set}" ] || return 0
  value=$(INPUT=$2 yq '.on.workflow_call.inputs[strenv(INPUT)].default' "$here/../.github/workflows/go-release.yml") ||
    refuse "yq (v4, as the hosted images have it) cannot read go-release.yml's input $2"
  case $value in
  null | *$'\n'*) refuse "go-release.yml's input $2 has no default of one line: '$value'" ;;
  esac
  printf -v "$1" '%s' "$value"
}
default_of ENGINE_IMAGE engine-image
default_of SYSTEM_PACKAGES system-packages
default_of GOFLAGS_IN cgo-goflags
default_of CFLAGS_IN cgo-cflags
default_of LDFLAGS_IN cgo-ldflags
default_of LDFLAGS_WINDOWS cgo-ldflags-windows
default_of ENGINE_PATH engine-path
default_of EPOCH_IN source-date-epoch
[ -n "$ENGINE_IMAGE" ] || refuse "ENGINE_IMAGE is empty: the release then builds on its runner, which this check does not do"

if [ -z "${VERSION:-}" ]; then
  commit=$(git -C "$WORKSPACE" rev-parse --verify HEAD) || refuse "the checkout has no commit"
  VERSION=0.0.0-dry.${commit:0:7}
fi
VERSION=${VERSION#v}
DRY_RUN=1
export TARGET ENGINE_COMMAND CGO WORKSPACE ENGINE_IMAGE SYSTEM_PACKAGES GOFLAGS_IN CFLAGS_IN LDFLAGS_IN LDFLAGS_WINDOWS ENGINE_PATH EPOCH_IN VERSION DRY_RUN

# The engine job starts with none of these, and release-container.sh passes on each one that is set: a
# caller's job has CGO_ENABLED from setup-go-lib's cgo.
unset CGO_ENABLED GOFLAGS CGO_CFLAGS CGO_LDFLAGS CGO_LDFLAGS_FOR_TARGET SOURCE_DATE_EPOCH ENGINE_BUILD_ID
if [ "$CGO" = true ]; then
  flags=$(mktemp) || refuse "no temporary file for the cgo flags"
  CONTAINER=$ENGINE_IMAGE GITHUB_ENV=$flags bash "$here/release-cgo.sh" || { rm -f "$flags"; exit 1; }
  while IFS= read -r line; do
    export "${line?}"
  done <"$flags"
  rm -f "$flags"
fi
exec bash "$here/release-container.sh"
