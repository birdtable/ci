# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a value that is not JSON is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'it is not JSON' 'long-runs.yml'
  unusable 'it is not JSON' '{"workflow": "long-runs.yml",'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='|| why='
break_to='|| why=good #'
