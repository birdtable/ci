# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# One level only: ci:a gives ci:b, and ci:b's own mapping to ci:os is not followed.
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_MACOS=label INPUT_OS_PR='["ubuntu-latest"]' INPUT_OS_LABEL='["macos-latest"]' INPUT_LABELS='["ci:a"]' INPUT_LABEL_IMPLIES='{"ci:a":["ci:b"],"ci:b":["ci:os"]}'; }
check() {
	want os '["ubuntu-latest"]'
	want_reason "label ci:a: also gives ci:b"
}
break_from='	if has "$labels" "${pair% *}" && ! has "$labels$label_added" "${pair#* }"; then'
break_to='	if has "$labels$label_added" "${pair% *}" && ! has "$labels$label_added" "${pair#* }"; then'
