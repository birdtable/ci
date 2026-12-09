# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A package with files for one system only is a package, not gone (rule 3), when it holds a change.
prepare() {
	mkdir winonly
	printf 'package winonly\n' >winonly/only_windows.go
}
change() { printf '// a comment\n' >>winonly/only_windows.go; }
check() {
	want full false
	want_set pkgs ./winonly
}
break_from='export GRAPH_SYSTEMS
'
break_to='export GRAPH_SYSTEMS=linux/amd64
'
