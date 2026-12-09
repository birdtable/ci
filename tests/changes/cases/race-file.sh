# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# With a race file, race runs only on the domains holding a reached package on the list.
prepare() { printf 'kernel/jobs\n' >.github/ci/race.txt; }
change() { printf '// a comment\n' >>app/web/web.go; }
settings() { export INPUT_RACE_FILE=.github/ci/race.txt; }
check() {
	want full false
	want domains '["app"]'
	want race-parts '[]'
}
break_from='		if ! $have_race || has "$labels" ci:race-all; then race_domains="$race_domains$dom$nl"; continue; fi
		for line in $pkgs_in; do'
break_to='		race_domains="$race_domains$dom$nl"; continue
		for line in $pkgs_in; do'
