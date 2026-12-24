# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# macos: auto on a whole-tree run adds macOS with no darwin file anywhere, so go-lib/proof.sh needs no
# rule of its own for auto.
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto INPUT_LABELS='["ci:full"]'; }
check() {
	want full true
	want os '["ubuntu-latest","windows-latest","macos-latest"]'
}
break_from='	auto) { $full || [ -n "$darwin_files" ]; } && add_mac=true ;;'
break_to='	auto) [ -n "$darwin_files" ] && add_mac=true ;;'
