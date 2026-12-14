# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# In go-lib.yml, go-nightly.yml, go-flake-hunt.yml, go-release-proof.yml and go-golden-update.yml, every job
# that runs the caller's tests (test.sh, extra-check.sh, fuzz.sh, golden-test.sh) runs go-lib/userns.sh in a
# step before them. A job whose step is gone, or after its tests, is red.
break_file=go-lib/rules.sh
break_from='if (gotests[j] && !(userns[j] && userns[j] < gotests[j])) bad('
break_to='if (0) bad('
mutate_one() { # $1 the workflow's name, $2 a perl regex of its text, the first match replaced by $3 (/ee: "$1" and the like)
  mkdir -p "$work"
  FROM=$2 TO=${3:-} perl -0777 -ne 'my $n = s/$ENV{FROM}/q{"} . $ENV{TO} . q{"}/ee; exit 1 unless $n; print' \
    "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "mutate_one: '$2' is not in $1.yml"
}
# The step, with its comment, in the job named by the regex before it (\K: only the step is matched).
in_job() { printf '(?s)\\n  %s:\\n(?:(?!\\n  [a-z][a-z0-9-]*:\\n).)*?\\K' "$1"; }
step='      # A GitHub-hosted Ubuntu runner lets a test[^\n]*\n      - name: let a test make a user namespace\n(?:        [^\n]*\n)+?(?=      [-#])'
check() {
  local w j
  for w in go-lib go-nightly go-flake-hunt go-release-proof go-golden-update; do
    run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/$w.yml"
    want_exit 0
  done

  # Gone, from a test job, an extra check, a fuzz job, a release proof's extra check and a golden update.
  for j in go-lib:unit go-lib:os-leg go-lib:race go-lib:live go-lib:extra-check go-lib:hunt go-nightly:unit \
    go-nightly:race-macos go-nightly:extra-check go-nightly:fuzz go-flake-hunt:hunt go-flake-hunt:hunt-macos \
    go-release-proof:extra-check go-golden-update:update; do
    w=${j%%:*}
    mutate_one "$w" "$(in_job "${j#*:}")$step"
    run go-lib/rules.sh "WORKFLOW=$w.yml"
    want_exit 1
    want_says "job ${j#*:}: runs the caller's tests with no user namespace step before them"
  done

  # After the tests: unit's step moved past its test step.
  mutate_one go-lib "$(in_job unit)($step)((?:      - name: test\\n(?:        [^\\n]*\\n)+?))(?=      [-#])" '$2$1'
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says "job unit: runs the caller's tests with no user namespace step before them"
}
