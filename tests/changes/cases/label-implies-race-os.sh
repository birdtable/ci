# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# label-implies: a label the caller maps gives the labels it maps to, here ci:os and ci:race-all.
prepare() { printf 'kernel/jobs\n' >.github/ci/race.txt; }
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_RACE_FILE=.github/ci/race.txt INPUT_MACOS=label INPUT_OS_PR='["ubuntu-latest"]' INPUT_OS_LABEL='["macos-latest"]' INPUT_LABELS='["ci:big"]' INPUT_LABEL_IMPLIES='{"ci:big":["ci:os","ci:race-all"]}'; }
check() {
	want os '["ubuntu-latest","macos-latest"]'
	want race-parts '["app"]'
	want_reason "label ci:big: also gives ci:os"
	want_reason "label ci:big: also gives ci:race-all"
}
break_from='labels="$labels$label_added"'
break_to=':'
