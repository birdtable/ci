# shellcheck shell=bash
# How old a night is, for a release's two reads of the caller's nightly: go-lib/release-nightly.sh and
# go-lib/release-nightly-jobs.sh source this file. Its page: docs/go-release.md, "nightly-vuln" and
# "nightly-jobs".
#
# In (environment): NOW (epoch seconds; the clock when unset).
now=${NOW:-$(date -u +%s)}
# The oldest a night may be where a release asks for a young one: two days.
# shellcheck disable=SC2034 # the scripts that source this file read it
night_max=172800

# night_age <created_at> sets age, the seconds from then to now; it fails on what is not a time. A run
# keeps its created_at when it is run again, so a rerun makes no night younger.
night_age() {
  local began
  began=$(jq -n -r --arg at "$1" '$at | fromdateiso8601' 2>/dev/null) || return 1
  # shellcheck disable=SC2034 # as above
  age=$((now - began))
}
