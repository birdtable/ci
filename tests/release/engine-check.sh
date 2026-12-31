# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh, with docker and go stubbed: a cgo target's flags, which release-cgo.sh writes to
# GITHUB_ENV, reach the container in the one step; a setting that is not set has go-release.yml's own
# default, and one that is set, empty too, is kept; a target that is not cgo gets none of the job's own cgo
# environment; engine-command's exit status is the check's. Refused, with no container started: no target,
# a darwin one, no command, a CGO that is no boolean, an image that is not by digest or is empty,
# a cgo target of another architecture than the runner's, and an input of go-release.yml with no default. The
# other four refusals are engine-check-*.sh, a case each, and windows_amd64 is windows-linux-engine-check.sh.
# Needs yq.
default_in_file() { # $1 an input of go-release.yml -> its default, read without yq
  INPUT="$1:" awk '/^      [a-z]/ { on = $1 == ENVIRON["INPUT"] } on && $1 == "default:" { sub(/^ *default: */, ""); print }' \
    "$CI/.github/workflows/go-release.yml"
}
engine_check() { # $@ NAME=value
  mkdir -p "$out_dir"
  ln -sfn "$CI" "$out_dir/birdtable-ci"
  run go-lib/engine-check.sh GITHUB_WORKSPACE="$work" RUNNER_OS=Linux RUNNER_ARCH=ARM64 GITHUB_ENV="$work/job-env" "$@"
}
refused() { # $1 what the log says, $2... NAME=value
  engine_check "${@:2}"
  want_exit 1
  want_says "$1"
  want_not_says 'docker run'
}
check() {
  local image='debian:12@sha256:0000000000000000000000000000000000000000000000000000000000000001' commit
  stub_cmd go 'echo "$RUNNER_TEMP/$2"'
  # docker run prints each variable it is given by name with its value, as the container would see it.
  stub_cmd docker 'case $1 in
image) echo "sha256:feed linux/arm64" ;;
run)
  echo "docker run"
  while [ "$#" -gt 0 ]; do
    if [ "$1" = -e ]; then case $2 in *=*) echo "in: $2" ;; *) echo "in: $2=${!2-<unset>}" ;; esac; shift; fi
    case $1 in *@sha256:*) echo "image: $1" ;; esac
    shift
  done
  exit "${DOCKER_EXIT:-0}" ;;
esac'
  put f.txt x
  commit=$(commit_work c)

  # Nothing set but the target, its cgo and the command: go-release.yml's defaults, and a dry run's version.
  engine_check TARGET=linux_arm64 CGO=true ENGINE_COMMAND='make engine' GOFLAGS=-mod=mod
  want_exit 0
  want_says "image: $(default_in_file engine-image)"
  want_says 'in: ENGINE_COMMAND=make engine'
  want_says 'in: TARGET=linux_arm64'
  want_says "in: VERSION=0.0.0-dry.${commit:0:7}"
  want_says 'in: DRY_RUN=1'
  want_says 'in: CGO=true'
  want_says 'in: CGO_ENABLED=1'
  want_says 'in: GOFLAGS=-trimpath -ldflags=-buildid='
  want_says "in: CGO_CFLAGS=-ffile-prefix-map=$work=."
  want_says "in: SOURCE_DATE_EPOCH=$(in_work git log -1 --format=%ct HEAD)"
  want_not_says 'GOFLAGS=-mod=mod'
  [ ! -s "$work/job-env" ] || fail "the flags were written to the job's own GITHUB_ENV"

  # The caller's own settings, one of them set empty.
  engine_check TARGET=linux_arm64 CGO=true ENGINE_COMMAND=c ENGINE_IMAGE="$image" SYSTEM_PACKAGES='jq libfoo-dev' \
    GOFLAGS_IN= CFLAGS_IN='-O2 -g' LDFLAGS_IN=-v EPOCH_IN=1700000000 VERSION=v1.2.3
  want_exit 0
  want_says "image: $image"
  want_says 'in: SYSTEM_PACKAGES=jq libfoo-dev'
  grep -qx 'in: GOFLAGS=' "$out_dir/log" || fail "GOFLAGS_IN set empty: got '$(grep 'in: GOFLAGS' "$out_dir/log")'"
  want_says 'in: CGO_CFLAGS=-O2 -g'
  want_says 'in: CGO_LDFLAGS=-v'
  want_says 'in: SOURCE_DATE_EPOCH=1700000000'
  want_says 'in: VERSION=1.2.3'

  # A target with no cgo: no flags, and none of the job's own.
  engine_check TARGET=linux_arm64 ENGINE_COMMAND=c CGO_ENABLED=1 GOFLAGS=-mod=mod CGO_CFLAGS=-O3
  want_exit 0
  want_says 'in: CGO=false'
  want_not_says 'in: CGO_ENABLED'
  want_not_says 'in: GOFLAGS'
  want_not_says 'in: CGO_CFLAGS'

  engine_check TARGET=linux_arm64 ENGINE_COMMAND=c DOCKER_EXIT=7
  want_exit 7

  refused 'engine-check: ?: no TARGET' ENGINE_COMMAND=c
  refused 'engine-check: darwin_arm64: only a linux_* target, or windows_amd64 with cgo, builds in a container' TARGET=darwin_arm64 ENGINE_COMMAND=c
  refused 'engine-check: linux_arm64: no ENGINE_COMMAND' TARGET=linux_arm64
  refused 'engine-check: linux_arm64: no ENGINE_COMMAND' TARGET=linux_arm64 ENGINE_COMMAND=' '
  refused "CGO is 'yes', not true or false" TARGET=linux_arm64 ENGINE_COMMAND=c CGO=yes
  refused "'debian:12' is not an image named by its digest" TARGET=linux_arm64 ENGINE_COMMAND=c ENGINE_IMAGE=debian:12
  refused 'ENGINE_IMAGE is empty' TARGET=linux_arm64 ENGINE_COMMAND=c ENGINE_IMAGE=
  refused 'its runner is ARM64, not X64' TARGET=linux_amd64 ENGINE_COMMAND=c CGO=true
  stub_cmd yq 'echo null'
  refused "go-release.yml's input engine-image has no default of one line: 'null'" TARGET=linux_arm64 ENGINE_COMMAND=c
  rm -f "$stub/yq"
}
break_file=go-lib/engine-check.sh
break_from='export "${line?}"'
break_to=': "${line?}"'
