# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# go.mod is tree-wide (row 1): everything runs, and the reason names the file.
change() { printf '\n// a comment\n' >>go.mod; }
check() {
	want full true
	want deps true
	want_reason "changes: everything runs: tree-wide: go.mod"
}
break_from='tree_wide_re=$(list_re "$(list_from "$tree_wide_list")")'
break_to='tree_wide_re='"'"'^$'"'"
