# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A rename counts under both names (--no-renames): moving a file from one package to another changes both.
change() { mv shell/conf/fish.yaml kernel/clock/fish.yaml; }
check() {
	want full false
	want_has pkgs ./shell
	want_has pkgs ./kernel/clock
}
break_from='git diff --name-only --no-renames -z "$base" "$head"'
break_to='git diff --name-only --diff-filter=AMR -M -z "$base" "$head"'
