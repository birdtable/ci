# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# ##[ in a name, which the runner reads as a command anywhere in a line, is broken.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a; ev run a 'TestOne##[error]x'; ev pass a 'TestOne##[error]x'; ev pass a)" NAMES=true
  want_exit 0
  want_line 'test darwin pass example.invalid/tc/a TestOne## [error]x'
  want_not_says '##['
}
break_file=actions/test-counts/run.sh
break_from=' | gsub("##\\["; "## [")'
break_to=''
