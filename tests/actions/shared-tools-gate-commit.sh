# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate compares the workspace's HEAD with the run's own commit: a push whose job checked out
# another commit, or none, writes nothing.
# shellcheck source=tests/actions/shared-tools-gate-common.sh
. "$suite_dir/shared-tools-gate-common.sh"
break_from='if [ "$head" != "$SHA" ]; then'
break_to='if false; then'
check() {
  local first
  put f 1
  first=$(commit_work one)
  put f 2
  sha=$(commit_work two)
  gate refs/heads/main push miss tk miss
  want_saves false true
  sha=$first
  gate refs/heads/main push miss tk miss
  want_saves false false
  want_says "not its own $first, and saves nothing"
  run actions/setup-go-lib/save/gate.sh "WORKSPACE=$work/none" "SHA=$sha" REF=refs/heads/main EVENT=push \
    SETUP_GO_LIB_KEY=k SETUP_GO_LIB_HIT=miss SETUP_GO_LIB_TOOLS_KEY=tk SETUP_GO_LIB_TOOLS_HIT=miss
  want_exit 0
  want_saves false false
}
