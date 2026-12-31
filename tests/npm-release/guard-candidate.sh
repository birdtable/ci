# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a release candidate ends green with nothing packed, and GitHub is not asked for its release.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers
  guard v1.4.0-rc.1
  want_exit 0
  want_out pack false
  want_out publish false
  want_summary 'npm-release: v1.4.0-rc.1 is a release candidate: nothing is packed and nothing is published'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[ "$prerelease" = true ]'
break_to='false'
