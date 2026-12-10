# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# parts=N on a domain's line gives domain-parts, from the base commit's file; parts=1 and a line with
# none give no entry, and one declaration serves a domain's other lines.
prepare() {
	printf 'kernel kernel/... parts=3\napp app/... parts=1\ncli cli\nmisc ...\n' >.github/ci/domains.txt
}
change() {
	printf '// a comment\n' >>kernel/clock/clock.go
}
check() {
	want_status 0
	want domain-parts '{"kernel":3}'
	want domains '["kernel","app"]'
}
break_from='map(select(.value > 1))'
break_to='map(select(.value > 3))'
