# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A built-in default keeps its row: a package's README.md is a document, not a change to the package.
change() { printf 'about\n' >kernel/clock/README.md; }
check() {
	want full false
	want docs true
	want test false
}
break_from='caller_re=$(list_re "$(list_from "$caller_globs")")'
break_to='caller_re=$(list_re "$(list_from "$caller_globs$nl**/*.md")")'
