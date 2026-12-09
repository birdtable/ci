# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# select: off runs everything, and says so.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_SELECT=off; }
check() {
	want full true
	want_reason "changes: everything runs: select is off"
}
break_from='[ "$sel" = off ] && everything "select is off"'
break_to=':'
