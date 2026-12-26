# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh, when the nightly / deps job of a run still going ended failed, cancelled or skipped:
# red, and the older run, which passed, is not read in its place.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
check() {
  local c
  for c in failure cancelled skipped; do
    going completed "\"$c\""
    red_for "the nightly / deps job of run 7 (workflow_dispatch) of long-runs.yml ended $c"
  done
}
# A job that ended without success is passed over, as one that has not ended is.
break_file=go-lib/release-nightly.sh
break_from='$2 != "completed" {'
break_to='$2 != "completed" || $3 != "success" {'
