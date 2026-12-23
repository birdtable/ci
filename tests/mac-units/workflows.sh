# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The table holds every path that a macOS job of the two workflows names, and each such job asks for its
# own answer: reads.mjs says how.
check() {
  local out
  out=$(YQ=${YQ:-yq} node "$suite_dir/reads.mjs" "$CI" "$root" 2>&1) || fail "${out%%$'\n'*}"
}
# node-prepare's line loses the folder its prepare script is in.
break_file=tools/mac-units/units.txt
break_from='actions/setup-node-npm/** tests/node-fixture/**'
break_to='actions/setup-node-npm/**'
