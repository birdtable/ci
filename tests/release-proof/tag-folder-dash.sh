# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A tag that starts with a dash is refused: the callers' tasks get the value.
# shellcheck source=tests/release-proof/tag-common.sh
. "$suite_dir/tag-common.sh"
check() {
  local bad
  for bad in -a/v1.0.0 -a/b/v1.0.0; do
    plan "TAG=$bad"
    want_exit 1
    want_says 'go-release-proof: refused: tag is not empty'
  done
}
break_file=go-lib/release-plan.sh
break_from='(^-|'
break_to='('
