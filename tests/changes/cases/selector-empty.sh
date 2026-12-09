# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A selector that prints nothing while Go code changed runs everything (rule 2).
prepare() { printf 'exit 0\n' >cli/select.sh; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want full true
	want_reason "rule 2: the selector printed no package"
}
break_from='				[ -z "$selected" ] && $code_changed && [ -z "$full_reasons" ] && everything "rule 2: the selector printed no package"'
break_to=''
