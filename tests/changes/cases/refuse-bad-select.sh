# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A select value outside the list is refused, never read as a narrower one.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_SELECT=packages; }
check() {
	want_status 1
	want full '<unset>'
}
break_from='case $sel in auto | domain | package | module | paths | off) ;; *) refuse "select is not one of auto domain package module paths off" ;; esac'
break_to=':'
