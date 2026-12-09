# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A change to a test file alone runs that package's tests and leaves the API job out.
change() { printf '// a comment\n' >>kernel/clock/clock_test.go; }
check() {
	want full false
	want test true
	want api false
	want_has pkgs ./kernel/clock
}
break_from='			case $f in *_test.go) ;; *) api_go="$api_go $fe" ;; esac'
break_to='			api_go="$api_go $fe"'
