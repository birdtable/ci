# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The race file is a setting, read at the base: a change to it runs everything (rule 7).
prepare() { printf 'kernel/jobs\n' >.github/ci/race.txt; }
change() { printf 'app/web\n' >>.github/ci/race.txt; }
settings() { export INPUT_RACE_FILE=.github/ci/race.txt; }
check() {
	want full true
	want_reason "changes: everything runs: rule 7: the race file changed (.github/ci/race.txt)"
}
break_from='			elif [ "$f" = "$race_file" ]; then everything "rule 7: the race file changed ($fe)"
'
break_to=''
