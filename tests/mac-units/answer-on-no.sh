# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# On a no a job takes no macOS runner: cgo-nightly's scan of darwin, which cgo puts on one, is left out.
check() {
  local out
  out=$(YQ=${YQ:-yq} node "$suite_dir/reads.mjs" "$CI" "$root" 2>&1) || fail "${out%%$'\n'*}"
}
break_file=.github/workflows/canary.yml
break_from="|| '[\"linux\", \"windows\"]' }}"
break_to="|| '[\"linux\", \"darwin\", \"windows\"]' }}"
