# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A reached package no line of the domains file holds runs everything (rule 3), never no test.
prepare() {
	printf 'kernel   kernel/...\napp      app/...\ncli      cli\n' >.github/ci/domains.txt
}
change() { printf '// a comment\n' >>shell/shell.go; }
check() {
	want full true
	want_reason "rule 3: no domain holds ./shell"
}
break_from='		if [ -z "$dom" ]; then everything "rule 3: no domain holds ./$d"; continue; fi'
break_to='		if [ -z "$dom" ]; then continue; fi'
