# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The step that runs go-lib/userns.sh has no if:, so it runs whenever the tests after it run, and its LABEL is
# its job's own runs-on, the label userns.sh judges: an if:, a fixed LABEL or none is red at the step.
break_file=go-lib/rules.sh
break_from='else if (usstep) bad(usstep,'
break_to='else if (0) bad(usstep,'
mutate_one() { # $1 the workflow's name, $2 a perl regex of its text, the first match replaced by $3 (/ee: "$1" and the like)
  mkdir -p "$work"
  FROM=$2 TO=${3:-} perl -0777 -ne 'my $n = s/$ENV{FROM}/q{"} . $ENV{TO} . q{"}/ee; exit 1 unless $n; print' \
    "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "mutate_one: '$2' is not in $1.yml"
}
name='      - name: let a test make a user namespace\n'
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  # An if: on the step.
  mutate_one go-lib "$name" "$name        if: runner.os == 'Linux'\n"
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says 'job unit: the user namespace step has an if:, or a LABEL other than'

  # LABEL fixed to ubuntu-latest, in go-nightly's unit.
  mutate_one go-nightly "(${name}        env:\n          LABEL: )\\\$\\{\\{ matrix.runner \\}\\}" '${1}ubuntu-latest'
  run go-lib/rules.sh WORKFLOW=go-nightly.yml
  want_exit 1
  want_says 'job unit: the user namespace step has an if:, or a LABEL other than the job'"'"'s runs-on (${{ matrix.runner }})'

  # No LABEL: in go-flake-hunt's hunt.
  mutate_one go-flake-hunt "(${name})        env:\n          LABEL: [^\n]*\n" '$1'
  run go-lib/rules.sh WORKFLOW=go-flake-hunt.yml
  want_exit 1
  want_says 'job hunt: the user namespace step has an if:, or a LABEL other than'
}
