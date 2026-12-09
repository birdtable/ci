#!/usr/bin/env bash
# The verdict suite: bash tests/run.sh verdict from the repository's root. Needs bash and jq.
#
# Each tests/verdict/<name>.json is run through actions/verdict/run.sh. Its "rules" say what run.sh
# must do: exit 1 and print "says", or exit 0 with "allowed-skips" (and print "says" when given).
# The whole action, alls-green included, runs on every fixture in standard-test.yml's
# verdict-fixtures job, which checks "expect". Two checks of that file follow: verdict-fixtures
# names every fixture, and verdict needs every job.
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

# Every fixture runs through the whole action in CI, and the matrix names no fixture that is gone.
files=$(for f in tests/verdict/*.json; do basename "$f" .json; done | sort | tr '\n' ' ')
matrix=$(grep -E '^ +fixture: \[' "$wf" | sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' ')
if [ "$files" = "$matrix" ]; then
  pass "verdict-fixtures runs every fixture"
else
  fail "verdict-fixtures runs every fixture" "files: $files; matrix: $matrix"
fi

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

echo "$fails failed"
[ "$fails" = 0 ]
