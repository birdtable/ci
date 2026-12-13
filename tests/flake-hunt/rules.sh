# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-flake-hunt.yml: the file as it is keeps them; a copy whose token also reads
# actions, whose hunt job has 30 minutes, or whose plan has 15, is red, naming the rule.
wf=.github/workflows/go-flake-hunt.yml
mutate() { # $1 text of the file, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-flake-hunt; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  mutate 'permissions:
  contents: read' 'permissions:
  contents: read
  actions: read' perms.yml
  rules perms.yml
  want_exit 1
  want_says 'permissions holds more than contents: read'

  mutate 'echo "JOB_START=$(date +%s)" >> "$GITHUB_ENV"' 'echo "JOB_START=0" >> "$GITHUB_ENV"' drift.yml
  rules drift.yml
  want_exit 1
  want_says "job hunt-macos: its steps are not hunt's, word for word"

  mutate '      max-parallel: ${{ fromJSON(needs.plan.outputs.max-parallel) }}' '      max-parallel: 5' uncapped.yml
  rules uncapped.yml
  want_exit 1
  want_says "job hunt-macos: strategy.max-parallel is not the plan's max-parallel"

  mutate '    timeout-minutes: ${{ matrix.minutes }}' '    timeout-minutes: 30' hunt30.yml
  rules hunt30.yml
  want_exit 1
  want_says 'job hunt: runs test.sh, and its timeout is not matrix.minutes'

  mutate '  plan:
    runs-on: ubuntu-latest
    timeout-minutes: 10' '  plan:
    runs-on: ubuntu-latest
    timeout-minutes: 15' plan15.yml
  rules plan15.yml
  want_exit 1
  want_says 'job plan: its timeout-minutes is not 10 at most'
}
# Any job may take any timeout: a 15-minute plan passes.
break_file=go-lib/rules.sh
break_from='    if (profile == "go-flake-hunt" && tmo[j] != "${{ matrix.minutes }}" && !(tmo[j] ~ /^([1-9]|10)$/))'
break_to='    if (0)'
