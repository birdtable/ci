# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A push is not narrowed, so a path-gated extra-checks entry is on whatever changed.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_EVENT=push INPUT_WHOLE_TREE_CHECKS='extra-check:cross tools/**'; }
check() {
	want full true
	want checks '{"lint": true, "api": true, "extra-check:cross": true}'
}
break_from='	$full && return 0
	local line'
break_to='	local line'
