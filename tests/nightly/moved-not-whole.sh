# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# moved.sh runs the night when the list of an earlier night's jobs is not whole, saying so, though a
# unit job is on it.
# shellcheck source=tests/nightly/moved-common.sh
. "$suite_dir/moved-common.sh"
check() {
  pages 0 66
  nightly
  want_exit 0
  want_out moved true
  want_says "moved: true: run 40's jobs cannot be judged, so the night runs: GitHub counts 66 jobs of it, and lists 65"
}
break_file=go-lib/moved.sh
break_from='  *) answer true "run'
break_to='  *) : "run'
