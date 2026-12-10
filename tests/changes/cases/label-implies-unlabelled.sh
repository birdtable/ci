# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A mapping gives nothing to a pull request that does not carry its key.
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_MACOS=label INPUT_OS_PR='["ubuntu-latest"]' INPUT_OS_LABEL='["macos-latest"]' INPUT_LABELS='["ci:other"]' INPUT_LABEL_IMPLIES='{"ci:big":["ci:os"]}'; }
check() {
	want os '["ubuntu-latest"]'
	want_no_reason "also gives"
}
break_from='	if has "$labels" "${pair% *}" && ! has "$labels$label_added" "${pair#* }"; then'
break_to='	if ! has "$labels$label_added" "${pair#* }"; then'
