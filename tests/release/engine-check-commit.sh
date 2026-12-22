# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh takes a dry run's version from the checkout's commit: a checkout with none is refused and
# starts no container. Needs yq.
check() {
  stub_cmd docker 'echo "docker run"'
  in_work git init -q
  run go-lib/engine-check.sh GITHUB_WORKSPACE="$work" RUNNER_OS=Linux RUNNER_ARCH=ARM64 TARGET=linux_arm64 ENGINE_COMMAND=c
  want_exit 1
  want_says 'engine-check: linux_arm64: the checkout has no commit'
  want_not_says 'docker run'
}
break_file=go-lib/engine-check.sh
break_from='|| refuse "the checkout has no commit"'
break_to='|| commit=0000000'
