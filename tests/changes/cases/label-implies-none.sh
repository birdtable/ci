# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# With no label-implies, ci:full gives the whole tree and no system: the default changes nothing.
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_MACOS=label INPUT_OS_PR='["ubuntu-latest"]' INPUT_OS_LABEL='["macos-latest"]' INPUT_LABELS='["ci:full"]'; }
check() {
	want full true
	want os '["ubuntu-latest"]'
	want_no_reason "also gives"
}
break_from="[ -n \"\$label_implies_json\" ] || label_implies_json='{}'"
break_to="[ -n \"\$label_implies_json\" ] || label_implies_json='{\"ci:full\":[\"ci:os\"]}'"
