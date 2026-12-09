# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A rule 5 found by the OS scan, after the packages were placed, still means everything for every
# output: every domain for unit and race, and the whole of each module (pkgs empty).
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto; }
stubs() {
	printf '#!/bin/sh\nexit 2\n' >"$1/grep"
	chmod +x "$1/grep"
}
check() {
	want full true
	want pkgs ''
	want domains '["kernel","app","cli","misc"]'
	want race-parts '["kernel","app","cli","misc"]'
}
break_from='		pkgs='"''"'
		decide
'
break_to='		pkgs='"''"'
'
