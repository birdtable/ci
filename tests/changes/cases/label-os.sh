# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The label ci:os widens the systems, over the same packages; it never narrows.
change() { printf '// a comment\n' >>cli/cli.go; }
settings() { export INPUT_MACOS=never INPUT_OS_PR='["ubuntu-latest"]' INPUT_LABELS='["ci:os"]'; }
check() {
	want full false
	want os '["ubuntu-latest","macos-latest","windows-latest"]'
	want_set pkgs ./cli
	want_reason "label ci:os: adds macos-latest windows-latest, over the same packages"
}
break_from='		for o in $os_label; do has "$os_list$nl" "$o" || os_list="$os_list${os_list:+$nl}$o"; done'
break_to='		:'
