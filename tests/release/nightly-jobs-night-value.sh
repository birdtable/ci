# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a night that is not "newest" is red, and GitHub is asked nothing; so is another key beside it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local v
  for v in "\"commit\"" "\"\"" "\"newest \"" "\"Newest\"" null true "[\"newest\"]"; do
    unusable "night is not \"newest\", the one value it takes" "{\"workflow\": \"long-runs.yml\", \"night\": $v, \"jobs\": [\"$smoke\"]}"
  done
  unusable "its keys are not workflow and jobs alone, beside night" "{\"workflow\": \"long-runs.yml\", \"night\": \"newest\", \"days\": 9, \"jobs\": [\"$smoke\"]}"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='elif $asks and $night != "newest"'
break_to='elif false'
