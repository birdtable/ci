# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A pull_request run made at or after the merge is no proof: a closed pull request can be given another base.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$pr_runs" '.workflow_runs[0] |= (.created_at = "2026-05-01T12:00:00Z" | .run_started_at = .created_at)'
  find_run
  refused 'run 900 does not count: it was made at 2026-05-01T12:00:00Z, not before the merge at 2026-05-01T12:00:00Z'
}
break_file=go-lib/proof-join-run.sh
break_from='elif $event == "pull_request" and .created_at >= $merged then'
break_to='elif false then'
