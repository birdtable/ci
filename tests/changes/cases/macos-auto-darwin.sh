# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# macos: auto adds macOS when a reached package has a file for darwin (a suffix or a build line).
prepare() { printf '//go:build darwin\n\npackage clock\n' >kernel/clock/mac.go; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto; }
check() {
	want full false
	want os '["ubuntu-latest","windows-latest","macos-latest"]'
}
break_from='	auto) { $full || [ -n "$darwin_files" ]; } && add_mac=true ;;'
break_to='	auto) $full && add_mac=true ;;'
