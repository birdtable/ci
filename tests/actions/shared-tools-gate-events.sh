# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate names its events: any other writes nothing, on its own ref and on main's, which
# pull_request_target, workflow_run and issue_comment have.
# shellcheck source=tests/actions/shared-tools-gate-common.sh
. "$suite_dir/shared-tools-gate-common.sh"
break_from='if [ "$REF" = refs/heads/main ] && [ -n "$writes" ]; then'
break_to='if [ "$REF" = refs/heads/main ]; then'
check() {
  local event ref
  put f 1
  sha=$(commit_work c)
  for event in pull_request pull_request_target workflow_run issue_comment merge_group PUSH push_x ''; do
    for ref in refs/heads/main refs/pull/7/merge refs/heads/gh-readonly-queue/main/pr-7; do
      gate "$ref" "$event" miss tk miss
      want_saves false false
      want_says "$event on $ref reads the cache only"
    done
  done
}
