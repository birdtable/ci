# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A tag with an empty folder part, or a leading slash, is refused.
# shellcheck source=tests/release-proof/tag-common.sh
. "$suite_dir/tag-common.sh"
check() {
  local bad
  for bad in a//v1.0.0 /v1.0.0; do
    plan "TAG=$bad"
    want_exit 1
    want_says 'go-release-proof: refused: tag is not empty'
  done
}
break_file=go-lib/release-plan.sh
break_from='([A-Za-z0-9._-]+/)*v[0-9]+\.[0-9]+\.[0-9]+(-rc'
break_to='([A-Za-z0-9._-]*/)*v[0-9]+\.[0-9]+\.[0-9]+(-rc'
