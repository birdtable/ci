# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate, for the shared tools' entry: written from main's schedule or dispatch at its own
# commit, after a miss, and by no pull request, never when the entry was restored whole (exact), and never
# when the tools were installed with the cache off. The cache's own entry is judged apart from it.
# main's push is shared-tools-gate-push.
# shellcheck source=tests/actions/shared-tools-gate-common.sh
. "$suite_dir/shared-tools-gate-common.sh"
break_from='if [ "${SETUP_GO_LIB_TOOLS_HIT:-}" = miss ]; then'
break_to='if [ "${SETUP_GO_LIB_TOOLS_HIT:-}" != off ]; then'
check() {
  put f 1
  sha=$(commit_work c)
  gate refs/heads/main schedule miss tk miss
  want_saves true true
  gate refs/heads/main workflow_dispatch exact tk miss
  want_saves false true
  gate refs/heads/main schedule miss tk exact
  want_saves true false
  gate refs/heads/main schedule miss tk off
  want_out save-tools false
  gate refs/heads/main schedule miss '' ''
  want_saves true false
  gate refs/pull/7/merge pull_request miss tk miss
  want_saves false false
  sha=0000000000000000000000000000000000000000
  gate refs/heads/main schedule miss tk miss
  want_saves false false
}
