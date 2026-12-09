# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# domain-pkgs gives each domain's own reached packages, so the unit job of a domain runs those and no
# other domain's: kernel/clock reaches kernel/jobs, app/watch and app/web.
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
check() {
	want full false
	want domain-pkgs '{"app":"./app/watch ./app/web","kernel":"./kernel/clock ./kernel/jobs"}'
	want domains '["kernel","app"]'
}
break_from='		| map({key: .[0][0], value:'
break_to='		| map({key: "all", value:'
