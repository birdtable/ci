# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a calling job named unit: its gate and deps are no unit jobs, so its run of
# deps alone is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
skipped='unit / unit ${{ matrix.domain }}'
check() {
  good
  jobs_of 7 "$(a_job "$skipped" skipped)" "$(a_job 'unit / deps')" "$(a_job 'unit / gate')"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag ran no unit job to its end (\"unit\")" \
    '{"workflow": "long-runs.yml", "jobs": ["unit / gate"]}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='select($parts[-1] | startswith("unit "))'
break_to='select($name | test("(^| / )unit "))'
