# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# moved.sh reads every page of an earlier night's jobs: a unit job on the third page counts as one on
# the first does.
# shellcheck source=tests/nightly/moved-common.sh
. "$suite_dir/moved-common.sh"
check() {
  pages 0 65
  nightly
  want_exit 0
  want_out moved false
  want_says "moved: false: run 40 tested $sha already"
}
break_file=go-lib/moved.sh
break_from='  read_jobs "$id" moved
'
break_to='  listed=$(ask "repos/$REPO/actions/runs/$id/jobs?filter=latest&per_page=30&page=1")
'
