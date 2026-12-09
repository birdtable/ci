# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# macos: label leaves macOS out until the pull request carries ci:os.
change() { printf '// a comment\n' >>cli/cli.go; }
settings() { export INPUT_MACOS=label; }
check() {
	want full false
	want os '["ubuntu-latest","windows-latest"]'
}
break_from='	label) has "$labels" ci:os && add_mac=true ;;'
break_to='	label) add_mac=true ;;'
