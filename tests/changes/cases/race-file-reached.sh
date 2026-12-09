# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A reached package on the race list puts its domain in race-parts.
prepare() { printf 'kernel/jobs\n' >.github/ci/race.txt; }
change() { printf '// a comment\n' >>kernel/clock/clock.go; }
settings() { export INPUT_RACE_FILE=.github/ci/race.txt; }
check() {
	want full false
	want race-parts '["kernel"]'
}
break_from='			case $line in "$dom$tab"*) has "$race_list" "${line#*"$tab"}" && { race_domains="$race_domains$dom$nl"; break; } ;; esac'
break_to=':'
