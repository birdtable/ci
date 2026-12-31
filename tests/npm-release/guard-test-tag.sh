# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a test tag ends green with nothing packed, and GitHub is not asked for its release.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local t
  answers
  for t in v1.4.0-ci-test v1.4.0-ci-test.2 v1.4.0-rc.1-ci-test; do
    guard "$t"
    want_exit 0
    want_out pack false
    want_out publish false
    want_summary "npm-release: $t is a test tag: nothing is packed and nothing is published"
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[ "$mode" = test ] ||'
break_to='false ||'
