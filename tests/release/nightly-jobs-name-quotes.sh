# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a name with quotes and brackets is compared as it is.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local odd='nightly / extra-check "a" (b) [c] $d ubuntu-latest' v
  v=$(jq -c -n --arg n "$odd" '{workflow: "long-runs.yml", jobs: [$n]}')
  good
  jobs_of 7 "$(a_job "$odd")"
  green 7 "$v"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='select(.name == $name)'
break_to='select(.name | test($name))'
