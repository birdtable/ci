# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Every test job's counts step passes package-line and runner: a copy of go-lib.yml with the first
# of either taken out is red, naming the job.
check() {
  local k
  for k in package-line runner; do
    mkdir -p "$work/$k"
    cp "$CI/.github/workflows/go-lib.yml" "$work/$k/"
    K=$k perl -0777 -pi -e 's/\n {10}$ENV{K}: \$\{\{[^\n]*// or die "no such line\n"' "$work/$k/go-lib.yml" ||
      fail "mutate: go-lib.yml has no $k line"
    run go-lib/rules.sh "WORKFLOW=$k/go-lib.yml"
    want_exit 1
    want_says 'job unit: runs test.sh, and does not give test-counts package-line and runner'
  done
}
break_file=go-lib/rules.sh
break_from='(!lined[j] || !labelled[j])'
break_to='(!lined[j] && !labelled[j])'
