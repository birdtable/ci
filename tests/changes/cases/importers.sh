# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A changed package reaches every package that imports it, tests included: kernel/clock is imported
# by kernel/jobs, which app/watch imports, and by app/web's external test.
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
check() {
	want full false
	want test true
	want_set pkgs "./kernel/clock ./kernel/jobs ./app/watch ./app/web"
	want domains '["kernel","app"]'
	want api true
	want_reason "unit cli, static cli: left out"
}
break_from='				R) has "$reached" "$a" || reached="$reached$a$nl" ;;'
break_to='				R) [ "$a" = kernel/clock ] && reached="$reached$a$nl" ;;'
