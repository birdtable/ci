# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The step that runs extra-check.sh is held to the entry's timeout by its own timeout-minutes, and is told the
# same minutes for its deadline: a step with no limit, a fixed one, or the job's minutes in its env is red, in
# each workflow go-lib/rules.sh reads.
of_step() { # $1 the workflow, $2 what its first such step becomes: a perl expression of $1 to $4
  mkdir -p "$work"
  TO=$2 perl -0777 -ne 'my $n = s/(      - name: the check\n)(        timeout-minutes: [^\n]*\n)((?:        [^\n]*\n)*?)(          MINUTES: [^\n]*\n)/$ENV{TO}/ee;
    exit 1 unless $n; print' "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "of_step: no such step in $1.yml"
}
check() {
  local w to
  for w in go-lib go-nightly go-release-proof; do
    run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/$w.yml"
    want_exit 0
    for to in '$1.$3.$4' '$1."        timeout-minutes: 10\n".$3.$4' '$1.$2.$3."          MINUTES: \${{ matrix.job-minutes }}\n"' '$1.$2.$3'; do
      of_step "$w" "$to"
      run go-lib/rules.sh "WORKFLOW=$w.yml"
      want_exit 1
      want_says 'job extra-check: the step that runs extra-check.sh does not take matrix.minutes'
    done
  done
}
break_file=go-lib/rules.sh
break_from='if (xcstep && !(steptmo == "${{ matrix.minutes }}" && xcmin)) bad('
break_to='if (0) bad('
