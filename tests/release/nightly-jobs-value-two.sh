# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: two values, or one that is no object, are red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'it is not one JSON object' "$one $one"
  unusable 'it is not one JSON object' '["long-runs.yml"]'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='if length != 1 or'
break_to='if length < 1 or'
