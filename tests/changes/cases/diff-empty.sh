# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# An empty diff is never read as "nothing changed": everything runs (rule 1).
change() { :; }
check() {
	want full true
	want skip false
	want_reason "rule 1: the diff is empty"
}
break_from='		everything "rule 1: the diff is empty"'
break_to='		:'
