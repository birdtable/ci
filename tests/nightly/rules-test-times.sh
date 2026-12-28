# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The two saves of go-nightly.yml's parts job, the seconds a package and the seconds a test: the file as it is keeps
# the rule. A copy whose second save has another key or the first one's, drops or loosens a condition, or reads the
# other save's output is red, naming the rule.
wf=.github/workflows/go-nightly.yml
mutate() { # $1 text of the file, its last match replaced, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = rindex($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { # $1 the copy, $2 what the rule says of it
  run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly
  want_exit 1
  want_says "job parts: $2"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  local save='go-lib-test-times-v1-${{ github.run_id }}-${{ github.run_attempt }}'
  mutate "$save" 'go-lib-times-v1-${{ github.run_id }}-${{ github.run_attempt }}-tests' twice.yml
  rules twice.yml 'a second cache save under the key of the test times'
  mutate "$save" 'setup-go-lib-${{ github.run_id }}' key.yml
  rules key.yml 'a cache save whose key is neither go-lib-times-v1- nor go-lib-test-times-v1-, the test times'

  # The last match of each condition is the second save's.
  local cond=("&& steps.check.outputs.tests == 'true'|" "&& steps.check.outputs.tests == 'true'|&& steps.check.outputs.times == 'true'"
    "&& needs.os-leg-macos.result != 'failure'|" "&& steps.check.outputs.tests == 'true'||| steps.check.outputs.tests == 'true'") c
  for c in "${cond[@]}"; do
    mutate "${c%%|*}" "${c#*|}" if.yml
    rules if.yml "the test times are saved on another run than a passed check of main's own commit by schedule or dispatch, with unit, os-leg and os-leg-macos not failed and a time written"
  done
}
break_file=go-lib/rules.sh
# The break lets two saves share a key.
break_from='timeskeys[timeskey]++'
break_to='0'
