# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A name with a line break and a workflow command in it stays on its one line, so no line of the list starts
# with ::. Letters of any script stay as they are.
# shellcheck source=tests/actions/test-counts-names-common.sh
. "$suite_dir/test-counts-names-common.sh"
check() {
  listed "$(ev start a; ev run a 'Tést\n::error title=x::y\r'; ev pass a 'Tést\n::error title=x::y\r'; ev pass a)" NAMES=true
  want_exit 0
  want_line 'test darwin pass example.invalid/tc/a Tést?::error title=x::y?'
  ! grep -q '^::error' "$out_dir/log" || fail "a line of the list starts with ::error"
}
break_file=actions/test-counts/run.sh
break_from='gsub("[^ -~\\p{L}\\p{N}]"; "?")'
break_to='.'
