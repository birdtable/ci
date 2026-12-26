# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh reads the newest run whose nightly / deps job has ended, whether or not the run
# has. A run still going without that job's end is passed over for an older one.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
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

  # A cancelled run whose job had succeeded counts.
  good
  listing workflow_dispatch "$(a_run 7 2026-12-10T03:00:00Z workflow_dispatch completed)"
  read_it
  want_exit 0

  # Passed over, and the older run is for other code.
  going in_progress null
  tree $night 'go.mod OLD'
  red_for "run 6 of long-runs.yml read $night, whose scanned files are not the tag's"
}
# A job that has not ended is judged as if it had.
break_file=go-lib/release-nightly.sh
break_from="END { exit !going }' <<<\"\$jobs\" && continue"
break_to="END { exit !going }' <<<\"\$jobs\" && :"
