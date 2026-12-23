# shellcheck shell=bash disable=SC2034,SC2154
# A change to public-text and its page alone leaves every macOS job of both workflows out, by name.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  base_with public-text/check.mjs docs/public-text.md
  put public-text/check.mjs changed
  put docs/public-text.md changed
  put .changes/unreleased/1.md new
  judge canary.yml
  want_left "$all_canary"
  want_out line "macOS left out of ${all_canary// /, }: none of the 3 changed files is one they read"
  judge_range "$base" "$head" standard-test.yml
  want_left go-proc
}
# The list of what no macOS job reads loses public-text.
break_file=tools/mac-units/units.txt
break_from='none public-text/** content/**'
break_to='none content/**'
