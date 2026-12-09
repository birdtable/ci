# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The label ci:full runs everything (rule 4).
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_LABELS='["ci:full"]'; }
check() {
	want full true
	want_reason "rule 4: labelled ci:full"
}
break_from='has "$labels" ci:full && everything "rule 4: labelled ci:full"'
break_to=':'
