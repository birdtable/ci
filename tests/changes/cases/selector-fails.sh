# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A selector that exits non-zero runs everything (rule 2).
prepare() { printf 'echo example.com/tree/cli\nexit 7\n' >cli/select.sh; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want full true
	want_reason "rule 2: the selector exited 7"
}
break_from='				everything "rule 2: the selector exited $status"'
break_to='				:'
