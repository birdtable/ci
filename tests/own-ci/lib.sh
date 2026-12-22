#!/usr/bin/env bash
# The own-ci suite: bash tests/run.sh own-ci [case] from the repository's root; the case
# this-repository is the check of this repository's own workflows. Needs bash, jq and yq.
#
# Each tests/own-ci/<case>/ is a folder of workflow files and a case.json: "exit", "says", and
# "break": {"from", "to"}, a text of own-ci.sh that, replaced once, must turn the case red: the
# planted break. "summary" lists every warning on the settings of the secrets scan, each a line of the job's
# summary too; a case without it has none. "checks" lists every error of a case on the required checks.
set -euo pipefail
cd "$(dirname "$0")/../.."

command -v yq >/dev/null || { echo "FAIL own-ci: yq is not on PATH"; exit 1; }

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# judge runs case folder $1 through the script at $2 and prints nothing when its rules hold.
judge() {
  local d=$1 script=$2 out status=0 want says
  # A case may name its repository ("repo" in case.json) and hold its own "exceptions" list; with
  # none, no workflow is deferred.
  # The planted break runs from a copy elsewhere, so the standard concurrency block is named, not found
  # beside it.
  : >"$summary"
  out=$(GITHUB_STEP_SUMMARY=$summary CASE_DIR=$d WORKFLOWS_DIR=$d GITHUB_REPOSITORY=$(jq -r '.repo // ""' "$d/case.json") PRIVATE=$(jq -r '.private // false' "$d/case.json") EXCEPTIONS_FILE=$d/exceptions \
    CONCURRENCY_FILE=actions/verdict/concurrency.yml TEST_CALLER_FILE=actions/verdict/test-caller.yml bash "$script" 2>&1) || status=$?
  want=$(jq -r '.exit // 0' "$d/case.json")
  says=$(jq -r '.says' "$d/case.json")
  if [ "$status" != "$want" ]; then
    echo "exit $status, want $want: $(tr '\n' ' ' <<<"$out")"
  elif ! grep -qF -- "$says" <<<"$out"; then
    echo "no line '$says' in: $(tr '\n' ' ' <<<"$out")"
  else
    # summary is every warning, and each line of it is in the job's summary.
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      grep -qxF -- "    $line" "$summary" || echo "no line '$line' in the summary: $(tr '\n' ' ' <"$summary")"
      grep -qxF -- "::warning title=secrets settings::$line" <<<"$out" || echo "no warning '$line' in: $(tr '\n' ' ' <<<"$out")"
    done < <(jq -r '.summary // [] | .[]' "$d/case.json")
    due=$(jq -r '.summary // [] | length' "$d/case.json")
    has=$(awk 'index($0, "::warning ") == 1 { n++ } END { print n + 0 }' <<<"$out")
    [ "$has" = "$due" ] || echo "$has warnings, want $due: $(tr '\n' ' ' <<<"$out")"
    # checks is every error, in order.
    if jq -e 'has("checks")' "$d/case.json" >/dev/null; then
      due=$(jq -r '.checks[] | "::error title=own-ci::" + .' "$d/case.json")
      has=$(grep '^::error ' <<<"$out") || true
      [ "$has" = "$due" ] || echo "the errors are not the case's: $(tr '\n' ' ' <<<"$out")"
    fi
    if ! jq -e 'has("summary")' "$d/case.json" >/dev/null && [ -s "$summary" ]; then
      echo "a summary where none is due: $(tr '\n' ' ' <"$summary")"
    fi
  fi
}

# A stand-in for gh: birdtable/ci's compare/<sha>...main says ahead for each sha (main is ahead of a commit
# it holds), diverged for a sha the case lists in its forks file (a commit in a fork alone), and behind
# for one in its past file (a commit past main's tip). A called workflow, read raw from
# birdtable/ci/contents/.github/workflows/<file>?ref=<ref>, is the case's called/<ref>/<file>, else its
# called/<file>, or this repository's own .github/workflows/<file> when the case has none: the file as it is, judged. A case
# holding called-fails cannot read it.
stub=$(mktemp -d)
summary=$(mktemp)
cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
if [ "$2" = -H ]; then
  [ ! -e "$CASE_DIR/called-fails" ] || exit 1
  file=${4#repos/birdtable/ci/contents/.github/workflows/}
  ref=${file##*\?ref=}
  file=${file%%\?ref=*}
  [[ $file =~ ^[A-Za-z0-9._-]+$ ]] || exit 1
  if [ -f "$CASE_DIR/called/$ref/$file" ]; then cat "$CASE_DIR/called/$ref/$file"; elif [ -f "$CASE_DIR/called/$file" ]; then cat "$CASE_DIR/called/$file"; else cat ".github/workflows/$file"; fi
  exit
fi
sha=${2#repos/birdtable/ci/compare/}
sha=${sha%...main}
if grep -qx "$sha" "$CASE_DIR/fails" 2>/dev/null; then exit 1; fi
if grep -qx "$sha" "$CASE_DIR/forks" 2>/dev/null; then echo diverged; exit 0; fi
if grep -qx "$sha" "$CASE_DIR/past" 2>/dev/null; then echo behind; exit 0; fi
echo ahead
STUB
chmod +x "$stub/gh"
export PATH="$stub:$PATH"

script=actions/verdict/own-ci.sh
text=$(cat "$script")
broken=$(mktemp)
cases=(tests/own-ci/*/)
case ${1:-} in
'') ;;
this-repository) cases=() ;;
*) cases=("tests/own-ci/$1/") ;;
esac
for d in ${cases[@]+"${cases[@]}"}; do
  d=${d%/}
  [ -f "$d/case.json" ] || { fail "own-ci/$(basename "$d")" "no such case"; continue; }
  name=own-ci/$(basename "$d")
  why=$(judge "$d" "$script")
  if [ -n "$why" ]; then
    fail "$name" "$why"
    continue
  fi
  if ! jq -e 'has("break")' "$d/case.json" >/dev/null; then
    pass "$name"
    continue
  fi
  from=$(jq -r '.break.from' "$d/case.json")
  to=$(jq -r '.break.to' "$d/case.json")
  case $text in
  *"$from"*) ;;
  *)
    fail "$name" "the planted break's text is not in $script"
    continue
    ;;
  esac
  # The copy, unbroken, must hold where it runs: a file it cannot find beside it would turn every case
  # red whatever the break.
  printf '%s\n' "$text" >"$broken"
  why=$(judge "$d" "$broken")
  if [ -n "$why" ]; then
    fail "$name" "the copy that takes the break is red unbroken: $why"
    continue
  fi
  printf '%s\n' "${text%%"$from"*}$to${text#*"$from"}" >"$broken"
  red_line=$(judge "$d" "$broken")
  if [ -z "$red_line" ]; then
    fail "$name" "the planted break stays green"
  else
    pass "$name red under its break"
  fi
done

# This repository's own workflows hold steps, so own-ci is red on them, but never for a job verdict that a
# dispatch can start: standard-test.yml's is the check a merge reads. The planted break is that file with
# the trigger.
by_hand='reports the required check verdict, and a workflow_dispatch can start it'
if [ "${1:-this-repository}" = this-repository ]; then
  here=$(mktemp -d)
  cp .github/workflows/*.yml "$here/"
  ours=$(CASE_DIR=$here WORKFLOWS_DIR=$here bash "$script" 2>&1) || true
  awk '{ print } $0 == "on:" { print "  workflow_dispatch:" }' .github/workflows/standard-test.yml >"$here/standard-test.yml"
  planted=$(CASE_DIR=$here WORKFLOWS_DIR=$here bash "$script" 2>&1) || true
  if ! grep -qF 'standard-test.yml: script-tests: has steps of its own' <<<"$ours"; then
    fail "no dispatch starts this repository's verdict" "own-ci did not read the files: $(head -c 300 <<<"$ours")"
  elif grep -qF "$by_hand" <<<"$ours"; then
    fail "no dispatch starts this repository's verdict" "$(grep -F "$by_hand" <<<"$ours")"
  elif ! grep -qF "standard-test.yml: verdict: $by_hand" <<<"$planted"; then
    fail "no dispatch starts this repository's verdict" "the planted break stays green"
  else
    pass "no dispatch starts this repository's verdict, red under its break"
  fi
  rm -rf "$here"
fi
rm -rf "$broken" "$stub" "$summary"

# The action runs the check unless own-ci is false, and before the proof is written.
at() { awk -v t="$1" 'index($0, t) { print NR; exit }' actions/verdict/action.yml; }
check=$(at 'GITHUB_ACTION_PATH/own-ci.sh"')
proof=$(at '- name: write the proof')
if [ -n "$check" ] && [ -n "$proof" ] && [ "$check" -lt "$proof" ] && [ -n "$(at "if: inputs.own-ci != 'false'")" ]; then
  pass "the action runs own-ci before the proof"
else
  fail "the action runs own-ci before the proof" "no own-ci step ahead of 'write the proof' in action.yml"
fi

echo "$fails failed"
[ "$fails" = 0 ]
