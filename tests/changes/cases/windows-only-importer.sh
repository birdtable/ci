# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The graph is read for every system a run tests, not the runner's alone: winjob imports kernel/clock
# only from a _windows.go file, so a Linux-only graph would never reach it, nor see its Windows file.
prepare() {
	mkdir winjob
	printf 'package winjob\n' >winjob/winjob.go
	printf 'package winjob\n\nimport _ "example.com/tree/kernel/clock"\n' >winjob/job_windows.go
}
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_MACOS=auto INPUT_BUILD_TARGETS='["linux/amd64","windows/amd64"]'; }
check() {
	want full false
	want_has pkgs ./winjob
	want targets '["linux/amd64","windows/amd64"]'
}
break_from='export GRAPH_SYSTEMS
'
break_to='export GRAPH_SYSTEMS=linux/amd64
'
