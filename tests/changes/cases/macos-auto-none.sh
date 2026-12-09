# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# macos: auto with no darwin file in the reached packages leaves macOS out.
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto; }
check() {
	want full false
	want os '["ubuntu-latest","windows-latest"]'
}
break_from='	auto) { $full || [ -n "$darwin_files" ]; } && add_mac=true ;;'
break_to='	auto) add_mac=true ;;'
