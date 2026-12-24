# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job that runs extra-check.sh takes its limit from the plan's job-minutes: the check's own minutes, which
# leave its set-up no time, a fixed limit, or none is red, in each workflow go-lib/rules.sh reads, whatever
# the job is called.
of_job() { # $1 the workflow, $2 what its first such limit becomes, a line or empty
  mkdir -p "$work"
  TO=$2 perl -0777 -ne 'my $n = s/(?<=\n)    timeout-minutes: \$\{\{ matrix\.job-minutes \}\}\n/$ENV{TO}/; exit 1 unless $n; print' \
    "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "of_job: no such limit in $1.yml"
}
want_red() { # $1 the workflow, $2 the job
  run go-lib/rules.sh "WORKFLOW=$1.yml"
  want_exit 1
  want_says "job $2: its timeout is not matrix.job-minutes"
}
check() {
  local w to
  for w in go-lib go-nightly go-release-proof; do
    for to in $'    timeout-minutes: ${{ matrix.minutes }}\n' $'    timeout-minutes: 20\n' ''; do
      of_job "$w" "$to"
      want_red "$w" extra-check
    done
  done
  of_job go-lib $'    timeout-minutes: 20\n'
  perl -0777 -pe 's/\n  extra-check:\n/\n  own-checks:\n/' "$work/go-lib.yml" >"$work/renamed.yml"
  mv "$work/renamed.yml" "$work/go-lib.yml"
  want_red go-lib own-checks
}
break_file=go-lib/rules.sh
break_from='tmo[j] != "${{ matrix.job-minutes }}"'
break_to='tmo[j] == ""'
