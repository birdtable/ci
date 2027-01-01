# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The newest is the one started last, by hand or not, wherever GitHub lists it: a red re-run of an older run counts.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  add_run "$hand_runs" 901 proofs.yml workflow_dispatch "$S" 2026-05-01T13:00:00Z
  find_run
  proven_by 901
  edit "$pr_runs" '.workflow_runs[0] |= (.run_started_at = "2026-05-01T14:00:00Z" | .run_attempt = 2 | .conclusion = "failure")'
  rm -f "$state/proof-run.json"
  find_run
  refused 'the newest run in which a named job ran is failure, not success, and an older one does not stand in for it: https://github.com/octo/words/actions/runs/900'
}
break_file=go-lib/proof-join-run.sh
break_from=$(cat <<'TEXT'
'sort_by(.run_started_at, .id) | reverse'
TEXT
)
break_to=$(cat <<'TEXT'
'sort_by(.created_at, .id) | reverse'
TEXT
)
