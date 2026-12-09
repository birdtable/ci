#!/usr/bin/env bash
# The verdict suite: bash tests/run.sh verdict from the repository's root. Needs bash and jq.
#
# Each tests/verdict/<name>.json is run through actions/verdict/run.sh. Its "rules" say what run.sh
# must do: exit 1 and print "says", or exit 0 with "allowed-skips" (and print "says" when given).
# The whole action, alls-green included, runs on every fixture in standard-test.yml's
# verdict-fixtures job, which checks "expect". Two checks of that file follow: verdict-fixtures and
# test-counts-fixtures name every fixture, and verdict needs every job.
set -euo pipefail
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

for f in tests/verdict/*.json; do
  name=$(basename "$f" .json)
  out=$(mktemp)
  set +e
  NEEDS=$(jq -c '.needs' "$f") \
    MAY_SKIP=$(jq -c '.["may-skip"] // []' "$f") \
    SKIP=$(jq -c 'if has("skip") then .skip else empty end' "$f") \
    HUNT=$(jq -r '.hunt // ""' "$f") \
    GITHUB_OUTPUT=/dev/stdout \
    bash actions/verdict/run.sh >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.rules.exit // 0' "$f")
  says=$(jq -r '.rules.says // ""' "$f")
  if [ "$status" != "$want_exit" ]; then
    fail "$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says" ] && ! grep -qF -- "$says" "$out"; then
    fail "$name" "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$want_exit" = 0 ] &&
    [ "$(grep '^allowed-skips=' "$out")" != "allowed-skips=$(jq -c '.rules["allowed-skips"]' "$f")" ]; then
    fail "$name" "$(grep '^allowed-skips=' "$out" || echo 'no allowed-skips'), want $(jq -c '.rules["allowed-skips"]' "$f")"
  else
    pass "verdict/$name"
  fi
  rm -f "$out"
done

wf=.github/workflows/standard-test.yml

# Every fixture runs through the whole action in CI, and each job's matrix names no fixture that is
# gone. matrix <job> prints the job's fixture list, sorted.
matrix() {
  awk -v job="  $1:" '$0 == job {j = 1; next} j && /^  [A-Za-z_]/ {exit} j && /^ +fixture: \[/ {print; exit}' "$wf" |
    sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' '
}
for pair in verdict-fixtures:tests/verdict/*.json test-counts-fixtures:tests/test-counts/*.jsonl; do
  job=${pair%%:*}
  files=$(for f in ${pair#*:}; do f=$(basename "$f"); echo "${f%.*}"; done | sort | tr '\n' ' ')
  if [ "$files" = "$(matrix "$job")" ]; then
    pass "$job runs every fixture"
  else
    fail "$job runs every fixture" "files: $files; matrix: $(matrix "$job")"
  fi
done

# verdict needs every other job of standard-test.yml, so no job can be red and the run still green.
jobs=$(awk '/^jobs:/ {in_jobs = 1; next} in_jobs && /^  [A-Za-z_][A-Za-z0-9_-]*:$/ {sub(/:$/, ""); sub(/^  /, ""); print}' "$wf" |
  grep -vx verdict | sort | tr '\n' ' ')
needs=$(awk '/^  verdict:$/ {v = 1} v && /^    needs: \[/ {print; exit}' "$wf" |
  sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' ')
if [ "$jobs" = "$needs" ]; then
  pass "verdict needs every job"
else
  fail "verdict needs every job" "jobs: $jobs; needs: $needs"
fi

# alls-green's python -m never imports from the caller's working directory: its step sets
# PYTHONSAFEPATH=1, and a python -P step before it refuses a Python that would ignore that.
act=actions/verdict/action.yml
safe=$(awk '/^    - name: / {step = $0} /^ +uses: re-actors\/alls-green@/ {a = step} /^ +PYTHONSAFEPATH: .1.$/ {p = step} END {print (a != "" && a == p) ? "yes" : "no"}' "$act")
guard=$(awk '/^ +run: python -P -c / {g = 1} /^ +uses: re-actors\/alls-green@/ {print g ? "yes" : "no"; exit}' "$act")
if [ "$safe $guard" = "yes yes" ]; then
  pass "alls-green runs with the working directory off sys.path"
else
  fail "alls-green runs with the working directory off sys.path" "PYTHONSAFEPATH on its step: $safe; python -P before it: $guard"
fi

# script-tests runs every suite of tests/run.sh but changes and content, which each have a job of
# their own name, with Go or with the content tools, that runs it; so no suite is left unrun.
for own in changes content; do
  if awk -v job="  $own:" -v run="bash tests/run.sh $own" '$0 == job {s = 1; next} s && /^  [a-z-]+:$/ {exit} s && index($0, run) {found = 1} END {exit !found}' "$wf"; then
    pass "the $own job runs the $own suite"
  else
    fail "the $own job runs the $own suite" "no job '$own' in $wf runs 'bash tests/run.sh $own'"
  fi
done
suites=$(for d in tests/*/lib.sh; do basename "$(dirname "$d")"; done | grep -vx -e changes -e content | sort | tr '\n' ' ')
ran=$(awk '/^  script-tests:$/ {s = 1} s && /for suite in / {sub(/.*for suite in /, ""); sub(/; do.*/, ""); print; exit}' "$wf" |
  tr ' ' '\n' | grep -v '^$' | sort | tr '\n' ' ')
if [ "$suites" = "$ran" ]; then
  pass "script-tests runs every suite"
else
  fail "script-tests runs every suite" "suites: $suites; script-tests: $ran"
fi

echo "$fails failed"
[ "$fails" = 0 ]
