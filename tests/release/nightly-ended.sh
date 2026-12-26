# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh reads the newest run whose nightly / deps job has ended, whether or not the run
# has. A run still going without that job's end is passed over for an older one; an ended job that did
# not succeed is red, and no older success is read in its place. A full page of runs hides older ones,
# so nothing older than it is read.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
going() { # $1 the deps job's status, "" for no such job yet, $2 its conclusion as JSON
  good
  listing workflow_dispatch "$(a_run 7 2026-12-10T03:00:00Z workflow_dispatch in_progress)"
  listing schedule "$(a_run 6 2026-12-09T03:00:00Z schedule)"
  answer repos/o/r/actions/runs/6 "{\"head_sha\":\"$night\"}"
  deps 6 success
  if [ -z "$1" ]; then
    deps 7 ''
  else
    page 7 1 "{\"total_count\":1,\"jobs\":[{\"name\":\"nightly / deps\",\"status\":\"$1\",\"conclusion\":$2}]}"
  fi
}
check() {
  going completed '"success"'
  read_it
  want_exit 0
  want_says 'run 7 (workflow_dispatch)'

  local s
  for s in '' queued in_progress; do
    going "$s" null
    read_it
    want_exit 0
    want_says 'run 6 (schedule)'
  done

  local c
  for c in failure cancelled skipped; do
    going completed "\"$c\""
    red_for "the nightly / deps job of run 7 (workflow_dispatch) of long-runs.yml ended $c"
  done

  # A cancelled run whose job had succeeded counts.
  good
  listing workflow_dispatch "$(a_run 7 2026-12-10T03:00:00Z workflow_dispatch completed)"
  read_it
  want_exit 0

  # Passed over, and the older run is for other code.
  going in_progress null
  tree $night 'go.mod OLD'
  red_for "run 6 of long-runs.yml read $night, whose scanned files are not the tag's"

  # Ten runs still going fill the page: an older run of the other event is not read past them.
  good
  local runs10='' i
  for i in 0 1 2 3 4 5 6 7 8 9; do
    runs10+="${runs10:+,}$(a_run 2$i 2026-12-10T0$i:00:00Z workflow_dispatch in_progress)"
    deps 2$i ''
  done
  listing workflow_dispatch "$runs10"
  red_for 'no scheduled or dispatched run of long-runs.yml on main that could be read'
}
# A job that has not ended is judged as if it had.
break_file=go-lib/release-nightly.sh
break_from="END { exit !going }' <<<\"\$jobs\" && continue"
break_to="END { exit !going }' <<<\"\$jobs\" && :"
