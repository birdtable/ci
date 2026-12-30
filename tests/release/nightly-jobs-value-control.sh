# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a name with a control character is red, and is not printed.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'jobs holds a name with a control character' '{"workflow": "long-runs.yml", "jobs": ["a\n::notice::x"]}'
  want_not_says '::notice::'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='any(.[]; test("[[:cntrl:]]"))'
break_to='any(.[]; false)'
