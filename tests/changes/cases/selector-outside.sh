# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A selector line that is not a package of the modules runs everything (rule 2).
prepare() { printf 'echo example.com/tree/cli\necho example.com/elsewhere\n' >cli/select.sh; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want full true
	want_reason "rule 2: the selector printed a path outside the modules (line 2)"
}
break_from='					if [ -z "$d" ]; then everything "rule 2: the selector printed a path outside the modules (line $n)"; break; fi'
break_to='					[ -z "$d" ] && continue'
