# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# select: module runs every package of the modules for any Go change.
change() { printf '// a comment\n' >>cli/cli.go; }
settings() { export INPUT_SELECT=module; }
check() {
	want full false
	want_set pkgs "./kernel/clock ./kernel/jobs ./app/watch ./app/web ./cli ./internal/assets ./docs/mark ./shell"
}
break_from='	if [ "$grain" = module ]; then
		reached=$all_pkgs'
break_to='	if [ "$grain" = module ]; then
		reached=$changed_pkgs'
