# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job that can take a macOS runner has a line in the table: with none, no change would start it there.
check() {
  local out
  out=$(YQ=${YQ:-yq} node "$suite_dir/reads.mjs" "$CI" "$root" 2>&1) || fail "${out%%$'\n'*}"
}
break_file=tools/mac-units/units.txt
break_from='standard-test.yml go-proc go-lib/** actions/setup-go-lib/**'
break_to=''
