# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Which runners' test times the nightly takes rests on each job's state in its record, so go-lib/rules.sh
# holds the two steps that keep it: a unit job of go-nightly.yml whose state step is gone, reads another
# value or runs on fewer terms, whose upload moves off them, or that has a step which can turn it red
# after the two, is red.
wf=.github/workflows/go-nightly.yml
mutate() { # $1 text of the file, its first match replaced, $2 what it becomes
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/state.yml" ||
    fail "mutate: '$1' is not in $wf"
}
red() { # the copy is red, naming the unit job
  run go-lib/rules.sh "WORKFLOW=state.yml" PROFILE=go-nightly
  want_exit 1
  want_says "job unit: the job's state is not written into its record and uploaded as its last steps before the API calls' report"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # The first match of each is the unit job's.
  mutate "      - name: the job's state, in its record" "      - name: the job's state"
  red
  mutate 'STATE: ${{ job.status }}' 'STATE: success'
  red
  mutate "github.run_attempt != '1')" "github.run_attempt == '1')"
  red
  mutate "      - name: keep this part's record" "      - run: \"false\"
      - name: keep this part's record"
  red
  local report='      - name: report API calls
        if: always()
        env:
          JOB: unit'
  mutate "$report" "      - run: \"false\"
$report"
  red
}
break_file=go-lib/rules.sh
# The break judges nothing after the upload.
break_from='(held[job] == 2 && t != akwant && !report)'
break_to='0'
