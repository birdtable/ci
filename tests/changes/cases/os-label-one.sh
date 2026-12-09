# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# os-label says what ci:os adds: a caller that sets ["macos-latest"] gets macOS alone, never Windows.
change() { printf '// a comment\n' >>cli/cli.go; }
settings() {
	export INPUT_MACOS=never INPUT_OS_PR='["ubuntu-latest"]' INPUT_LABELS='["ci:os"]'
	export INPUT_OS_LABEL='["macos-latest"]'
}
check() {
	want full false
	want os '["ubuntu-latest","macos-latest"]'
	want_reason "label ci:os: adds macos-latest, over the same packages"
}
break_from='os_label=$(json_list os-label "${INPUT_OS_LABEL:-[\"macos-latest\", \"windows-latest\"]}")'
break_to='os_label=$(json_list os-label "[\"macos-latest\", \"windows-latest\"]")'
