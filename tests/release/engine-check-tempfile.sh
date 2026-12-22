# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh hands a cgo target's flags on in a temporary file: with none to be had it is refused, and
# starts no container that would build without the flags. Needs yq.
check() {
  stub_cmd docker 'echo "docker run"'
  stub_cmd mktemp 'exit 1'
  run go-lib/engine-check.sh GITHUB_WORKSPACE="$work" RUNNER_OS=Linux RUNNER_ARCH=ARM64 TARGET=linux_arm64 ENGINE_COMMAND=c CGO=true VERSION=1.0.0
  want_exit 1
  want_says 'engine-check: linux_arm64: no temporary file for the cgo flags'
  want_not_says 'docker run'
}
break_file=go-lib/engine-check.sh
break_from='|| refuse "no temporary file for the cgo flags"'
break_to='|| :'
