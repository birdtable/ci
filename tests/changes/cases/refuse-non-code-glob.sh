# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A caller's non-code glob that matches code is refused: it would let a code change skip every test.
change() { printf '// a comment\n' >>cli/cli.go; }
settings() { export INPUT_NON_CODE='cli/**'; }
check() {
	want_status 1
	want skip '<unset>'
}
break_from='				refuse "non-code glob matches $f, which is code" ;;'
break_to='				: ;;'
