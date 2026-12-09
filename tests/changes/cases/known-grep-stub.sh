# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Known bug 2: a grep that exits 2 (a missing file, a bad pattern, a broken grep on PATH) was read as
# "no match". The OS scan reads every exit status: 2 runs everything (rule 5).
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto; }
stubs() {
	printf '#!/bin/sh\nexit 2\n' >"$1/grep"
	chmod +x "$1/grep"
}
check() {
	want_status 0
	want full true
	want_reason "rule 5: grep exited 2 while reading "
}
break_from='			*) everything "rule 5: grep exited $status while reading $fe"; return 0 ;;'
break_to='			*) ;;'
