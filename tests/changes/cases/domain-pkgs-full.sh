# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# On a whole-tree run domain-pkgs is {}, so each domain's job runs every package of its domain and not
# only those placed before the run became whole-tree: here a rule 5 the OS scan finds after the
# packages were placed (as in late-full-every-output).
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto; }
stubs() {
	printf '#!/bin/sh\nexit 2\n' >"$1/grep"
	chmod +x "$1/grep"
}
check() {
	want full true
	want domain-pkgs '{}'
}
break_from='if ! $full && [ "$grain" != paths ]; then'
break_to='if [ "$grain" != paths ]; then'
