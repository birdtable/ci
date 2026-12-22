# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh reads go-release.yml's defaults with yq: one that cannot read the file (no yq, or not v4)
# is refused, and starts no container with an empty setting.
check() {
  stub_cmd docker 'echo "docker run"'
  stub_cmd yq 'exit 1'
  run go-lib/engine-check.sh GITHUB_WORKSPACE="$work" RUNNER_OS=Linux RUNNER_ARCH=ARM64 TARGET=linux_arm64 ENGINE_COMMAND=c VERSION=1.0.0
  want_exit 1
  want_says "engine-check: linux_arm64: yq (v4, as the hosted images have it) cannot read go-release.yml's input engine-image"
  want_not_says 'docker run'
}
break_file=go-lib/engine-check.sh
break_from='.github/workflows/go-release.yml") ||'
break_to='.github/workflows/go-release.yml") || true ||'
