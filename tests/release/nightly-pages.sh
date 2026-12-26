# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh reads a night's jobs past the first page: nightly / deps on page 2 passes, or is
# refused by its conclusion, as if it were on page 1.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
first='{"total_count":2,"jobs":[{"name":"nightly / fuzz","conclusion":"success"}]}'
check() {
  good
  page 7 1 "$first"
  page 7 2 '{"total_count":2,"jobs":[{"name":"nightly / deps","status":"completed","conclusion":"success"}]}'
  read_it
  want_exit 0
  want_summary 'nightly-vuln: passed in run 7'

  page 7 2 '{"total_count":2,"jobs":[{"name":"nightly / deps","status":"completed","conclusion":"failure"}]}'
  red_for 'the nightly / deps job of run 7 (workflow_dispatch) of long-runs.yml ended failure'
}
# The first page alone is read.
break_file=go-lib/release-nightly.sh
break_from='per_page=30" --paginate'
break_to='per_page=30"'
