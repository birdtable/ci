# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Non-code files alone (images): nothing runs but public-text.
change() { printf 'x' >cli/logo.png; mkdir -p art; printf '<svg/>' >art/mark.svg; }
check() {
	want full false
	want skip true
	want test false
}
break_from='	skip=false; $only_non_code && skip=true'
break_to='	skip=false'
