# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh outside a job's checkout, with no GITHUB_WORKSPACE, is refused and starts no container.
check() {
  stub_cmd docker 'echo "docker run"'
  run go-lib/engine-check.sh RUNNER_OS=Linux RUNNER_ARCH=ARM64 TARGET=linux_arm64 ENGINE_COMMAND=c
  want_exit 1
  want_says "engine-check: linux_arm64: no GITHUB_WORKSPACE: this runs in a job's checkout"
  want_not_says 'docker run'
}
break_file=go-lib/engine-check.sh
break_from='[ -d "$WORKSPACE" ] ||'
break_to='true ||'
