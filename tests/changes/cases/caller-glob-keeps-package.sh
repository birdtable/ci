# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A caller's own glob never takes a file out of its package: shell/conf/** added to docs makes
# fish.yaml a document and still a change to ./shell (row 8).
change() { printf 'more: 1\n' >>shell/conf/fish.yaml; }
settings() { export INPUT_DOCS='shell/conf/**'; }
check() {
	want full false
	want docs true
	want test true
	want_set pkgs ./shell
}
break_from='	matches "$1" "$caller_re" || return 0
	owner_of "$1" other'
break_to='	return 0'
