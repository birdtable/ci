# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# ci:full mapped to ci:os gives the os-label runners as well as the whole tree.
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_MACOS=label INPUT_OS_PR='["ubuntu-latest"]' INPUT_OS_LABEL='["macos-latest"]' INPUT_LABELS='["ci:full"]' INPUT_LABEL_IMPLIES='{"ci:full":["ci:os","ci:race-all"]}'; }
check() {
	want full true
	want os '["ubuntu-latest","macos-latest"]'
	want_reason "label ci:full: also gives ci:os"
}
break_from='labels="$labels$label_added"'
break_to=':'
