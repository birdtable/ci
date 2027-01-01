# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The second look at the run is green when nothing moved, and red when it was started again while its artifacts were read,
# or is no longer green. An empty answer is red too, though gh ended well.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  again() { run go-lib/proof-join-again.sh JOB=fetch REPO=octo/words GH_TOKEN=none "STATE=$state"; }
  looked="$R/actions/runs/900"
  new_world
  find_run
  proven_by 900
  a_run 900 test.yml pull_request "$H" 2026-05-01T10:00:00Z | answer "$looked"
  again
  want_exit 0
  want_says 'run 900 is still at attempt 1, and green'
  edit "$looked" '.run_attempt = 2'
  again
  want_exit 1
  want_says 'run 900 is no longer the run that was read: it is at attempt 2, and attempt 1 was read: it was started again'
  edit "$looked" '.run_attempt = 1 | .status = "queued" | .conclusion = null'
  again
  want_exit 1
  want_says 'run 900 is no longer the run that was read: it is queued, null'
  : | answer "$looked"
  again
  want_exit 1
  want_says "GitHub's answer for run 900 is empty"
  down "$looked"
  again
  want_exit 1
  want_says 'could not ask GitHub for run 900, which takes actions: read'
  rm -f "$state/proof-run.json"
  again
  want_exit 1
  want_says 'there is no run to look at again'
}
break_file=go-lib/proof-join-again.sh
break_from='elif .run_attempt != $first.attempt then'
break_to='elif false then'
