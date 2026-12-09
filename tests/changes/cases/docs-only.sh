# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A change to documents alone runs the docs job and no test.
change() { printf 'more\n' >>README.md; }
check() {
	want full false
	want test false
	want docs true
	want skip false
	want os '[]'
	want_reason "unit kernel, static kernel: left out"
}
break_from='docs_re=$(list_re "$(list_from "$default_docs$nl$caller_docs")")'
break_to='docs_re='"'"'^$'"'"
