# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A selector of your own can only add: one that prints only cli still leaves every package the pull
# request changed in the run.
prepare() { printf 'echo example.com/tree/cli\n' >cli/select.sh; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_SELECT_COMMAND='bash cli/select.sh'; }
check() {
	want full false
	want_set pkgs "./cli ./kernel/clock"
}
break_from='				for d in $changed_pkgs; do has "$reached" "$d" || reached="$reached$d$nl"; done
'
break_to=''
