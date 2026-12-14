# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# node-version and node-version-file: one or neither. node-version is a release (24, 24.11, 24.11.1), never
# a range, an alias or a v; node-version-file a path inside the repository. go-release-proof's plan refuses
# the same.
check() {
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run NODE_VERSION=24 NODE_VERSION_FILE=.nvmrc
  want_exit 1
  want_says 'go-lib: refused: node-version and node-version-file are both set: set one'
  for v in 'lts/*' latest '>=24' 24.x v24 '24.1.2.3' ' 24'; do
    run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run "NODE_VERSION=$v"
    want_exit 1
    want_says "go-lib: refused: node-version is '$v', which is not a release such as 24 or 24.11.1"
  done
  for f in /etc/nvmrc ../.nvmrc a/../../.nvmrc 'a\b' .. a/..; do
    run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run "NODE_VERSION_FILE=$f"
    want_exit 1
    want_says "go-lib: refused: node-version-file, $f, is not a path inside the repository"
  done
  for v in 24 24.11 24.11.1; do
    run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run "NODE_VERSION=$v"
    want_exit 0
  done
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run NODE_VERSION_FILE=.nvmrc
  want_exit 0
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' NODE_VERSION=24 NODE_VERSION_FILE=.nvmrc
  want_exit 1
  want_says 'go-release-proof: refused: node-version and node-version-file are both set: set one'
}
break_file=go-lib/lib.sh
break_from='  if [ -n "$1" ] && [ -n "$2" ]; then'
break_to='  if false; then'
