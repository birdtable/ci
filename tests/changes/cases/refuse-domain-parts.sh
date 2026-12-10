# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Two lines of one domain that give different parts are refused.
prepare() {
	printf 'kernel kernel/clock parts=3\nkernel kernel/jobs parts=2\nmisc ...\n' >.github/ci/domains.txt
}
change() {
	printf '// a comment\n' >>kernel/clock/clock.go
}
check() {
	want_status 1
	grep -qF 'kernel is given parts=3 and parts=2' "$out_dir/log" || fail "log: want the two parts named"
}
break_from='[ "${prior#* }" != "$dparts" ]'
break_to='false'
