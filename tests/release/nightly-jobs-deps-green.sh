# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a newest run that ran deps alone is refused, not passed over: red though the
# older full run at the commit was green.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
gate='nightly / gate'
skipped='nightly / unit ${{ matrix.domain }}'
check() {
  good
  jobs_of 6 "$(a_job 'nightly / unit all')" "$(a_job "$gate")"
  jobs_of 7 "$(a_job "$skipped" skipped)" "$(a_job "$gate")"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag ran no unit job to its end (\"nightly\")" \
    '{"workflow": "long-runs.yml", "jobs": ["nightly / gate"]}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='.conclusion != "success" and .conclusion != "failure"'
break_to='.conclusion == null'
