# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# moved.sh runs the night when a later page of an earlier night's jobs fails, naming the page and
# GitHub's error.
# shellcheck source=tests/nightly/moved-common.sh
. "$suite_dir/moved-common.sh"
check() {
  pages 3 65
  nightly
  want_exit 0
  want_out moved true
  want_says "moved: true: GitHub did not list run 40's jobs, page 3, so the night runs: gh: Server Error (HTTP 502)"
}
break_file=go-lib/moved.sh
break_from='  1) answer true "GitHub did not list'
break_to='  1) : "GitHub did not list'
