#!/usr/bin/env bash
# The verdict suite: bash tests/run.sh verdict from the repository's root. Needs bash and jq.
#
# Each tests/verdict/<name>.json is run through actions/verdict/run.sh. Its "rules" say what run.sh
# must do: exit 1 and print "says", or exit 0 with "allowed-skips" (and print "says" when given).
# The whole action, alls-green included, runs on every fixture in standard-test.yml's
# verdict-fixtures job, which checks "expect". tests/verdict/drain/<name>.json give drain-needs-label
# and an "event" (action, head_ref, draft, labels) and run through run.sh alone: the action reads the
# event from the run, which a job cannot fake. drain-label-not-a-drain runs the input through the
# whole action on this repository's own event, which is no drain. tests/verdict/own-ci/<name>.json give
# own-ci, or leave it out to take action.yml's default, and standard-test.yml's verdict-own-ci runs the
# whole action with none, false and another value. Checks of that file follow: verdict-fixtures and
# test-counts-fixtures name every fixture, verdict needs every job, and every copy of a pin agrees.
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# What the action gives run.sh when a caller passes no own-ci: the input's default in the action.yml $1.
own_ci_default() {
  awk '/^  own-ci:$/ {i = 1; next} i && /^  [a-z]/ {exit} i && $1 == "default:" {gsub(/\047/, "", $2); print $2; exit}' "$1"
}
own_ci=$(own_ci_default actions/verdict/action.yml)
planted=$(mktemp)
printf '%s\n' 'inputs:' '  proof:' "    default: 'true'" '  own-ci:' "    default: 'false'" '  after:' "    default: 'true'" >"$planted"
if [ "$own_ci" = true ] && [ "$(own_ci_default "$planted")" = false ]; then
  pass "own-ci is on by default"
else
  fail "own-ci is on by default" "action.yml's default is '$own_ci', and a planted false reads '$(own_ci_default "$planted")'"
fi
rm -f "$planted"

# judge runs fixture $1 through run.sh at $2 and prints nothing when its rules hold, else why not.
# Beside "exit", "says" and "allowed-skips", the rules may give "whole-call-skipped" (true or false,
# default false) and "proof-tree" (default empty), checked when run.sh exits 0; and "says-not", a text
# the log must not have, and "summary", one the job summary must have.
judge() {
  local f=$1 run=$2 out summary status want_exit says says_not in_summary
  out=$(mktemp)
  summary=$(mktemp)
  # "api-calls-files": the counts the run's jobs uploaded, each put in a folder of its own as verdict
  # finds them after its download.
  calls_dir=$(mktemp -d)
  jq -r '(.["api-calls-files"] // []) | to_entries[] | "\(.key) \(.value)"' "$f" |
    while read -r i n; do mkdir -p "$calls_dir/api-calls-$i" && echo "$n" >"$calls_dir/api-calls-$i/count"; done
  set +e
  NEEDS=$(jq -c '.needs' "$f") \
    MAY_SKIP=$(jq -c '.["may-skip"] // []' "$f") \
    SKIP=$(jq -c 'if has("skip") then .skip else empty end' "$f") \
    HUNT=$(jq -r '.hunt // ""' "$f") \
    CALL_SKIPPED=$(jq -r '.["call-skipped"] // false' "$f") \
    OTHER_LABEL=$(jq -r '.["other-label"] // false' "$f") \
    PROOF=$(jq -r '.proof // false' "$f") \
    DRAIN_NEEDS_LABEL=$(jq -r '.["drain-needs-label"] // ""' "$f") \
    API_BUDGET=$(jq -r '.["api-budget"] // ""' "$f") \
    EVENT_NAME=$(jq -r '.event.name // ""' "$f") \
    EVENT_ACTION=$(jq -r '.event.action // ""' "$f") \
    EVENT_LABEL=$(jq -r '.event.label // ""' "$f") \
    HEAD_REF=$(jq -r '.event.head_ref // ""' "$f") \
    DRAFT=$(jq -r '.event.draft // ""' "$f") \
    LABELS=$(jq -c '.event.labels' "$f") \
    OWN_CI=$(jq -r --arg default "$own_ci" 'if has("own-ci") then .["own-ci"] else $default end' "$f") \
    API_CALLS_DIR=$calls_dir \
    GITHUB_STEP_SUMMARY=$summary \
    GITHUB_OUTPUT=/dev/stdout \
    bash "$run" >"$out" 2>&1
  status=$?
  set -e
  rm -rf "$calls_dir"
  want_exit=$(jq -r '.rules.exit // 0' "$f")
  says=$(jq -r '.rules.says // ""' "$f")
  says_not=$(jq -r '.rules["says-not"] // ""' "$f")
  in_summary=$(jq -r '.rules.summary // ""' "$f")
  if [ "$status" != "$want_exit" ]; then
    echo "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says" ] && ! grep -qF -- "$says" "$out"; then
    echo "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says_not" ] && grep -qF -- "$says_not" "$out"; then
    echo "a line '$says_not' in: $(tr '\n' ' ' <"$out")"
  elif [ -n "$in_summary" ] && ! grep -qF -- "$in_summary" "$summary"; then
    echo "no line '$in_summary' in the summary: $(tr '\n' ' ' <"$summary")"
  elif [ "$want_exit" = 0 ] &&
    [ "$(grep '^allowed-skips=' "$out")" != "allowed-skips=$(jq -c '.rules["allowed-skips"]' "$f")" ]; then
    echo "$(grep '^allowed-skips=' "$out" || echo 'no allowed-skips'), want $(jq -c '.rules["allowed-skips"]' "$f")"
  elif [ "$want_exit" = 0 ] &&
    [ "$(grep '^whole-call-skipped=' "$out")" != "whole-call-skipped=$(jq -r '.rules["whole-call-skipped"] // false' "$f")" ]; then
    echo "$(grep '^whole-call-skipped=' "$out" || echo 'no whole-call-skipped'), want $(jq -r '.rules["whole-call-skipped"] // false' "$f")"
  elif [ "$want_exit" = 0 ] &&
    [ "$(grep '^proof-tree=' "$out")" != "proof-tree=$(jq -r '.rules["proof-tree"] // ""' "$f")" ]; then
    echo "$(grep '^proof-tree=' "$out" || echo 'no proof-tree'), want proof-tree=$(jq -r '.rules["proof-tree"] // ""' "$f")"
  fi
  rm -f "$out" "$summary"
}

# A fixture with "break": {"from", "to"} is run again on a copy of run.sh with that text replaced,
# once, and must then fail its rules: the planted break proves the fixture can go red.
broken_run() { # $1 fixture -> prints the broken copy's path, or fails saying why
  local from to s dst
  from=$(jq -r '.break.from' "$1")
  to=$(jq -r '.break.to' "$1")
  s=$(cat actions/verdict/run.sh; printf x)
  s=${s%x}
  case $s in *"$from"*) ;; *) echo "the planted break's text is not in run.sh"; return 1 ;; esac
  case ${s#*"$from"} in *"$from"*) echo "the planted break's text is in run.sh more than once"; return 1 ;; esac
  dst=$(mktemp)
  printf '%s' "${s%%"$from"*}$to${s#*"$from"}" >"$dst"
  printf '%s' "$dst"
}

for f in tests/verdict/*.json tests/verdict/drain/*.json tests/verdict/event/*.json tests/verdict/own-ci/*.json tests/proof/*.json; do
  name=$(basename "$(dirname "$f")")/$(basename "$f" .json)
  why=$(judge "$f" actions/verdict/run.sh)
  if [ -n "$why" ]; then
    fail "$name" "$why"
    continue
  fi
  if jq -e 'has("break")' "$f" >/dev/null; then
    if ! broken=$(broken_run "$f"); then
      fail "$name" "$broken"
      continue
    fi
    red_line=$(judge "$f" "$broken")
    rm -f "$broken"
    if [ -z "$red_line" ]; then
      fail "$name" "the planted break stays green"
      continue
    fi
    pass "$name red under its break: $red_line"
  else
    pass "$name"
  fi
done

wf=.github/workflows/standard-test.yml

# Every fixture runs through the whole action in CI, and each job's matrix names no fixture that is
# gone. matrix <job> prints the job's fixture list, sorted.
matrix() {
  awk -v job="  $1:" '$0 == job {j = 1; next} j && /^  [A-Za-z_]/ {exit} j && /^ +fixture: \[/ {print; exit}' "$wf" |
    sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' '
}
# The pairs are quoted and globbed only in the inner loop: with nullglob a word such as
# verdict-fixtures:tests/verdict/*.json names no file, so unquoted it vanished and nothing was checked.
for pair in 'verdict-fixtures:tests/verdict/*.json' 'test-counts-fixtures:tests/test-counts/*.jsonl'; do
  job=${pair%%:*}
  # shellcheck disable=SC2086 # the glob is meant to expand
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

# A pin copied into several jobs (actionlint's, shellcheck's and yq's are) has one value in every copy,
# so no job runs a tool the others refuse. pin_copies <file> prints "KEY value" for each literal
# <TOOL>_VERSION or <TOOL>_SHA256 line; pins_differ <file> prints each key whose copies differ. The
# check runs on a file built here with one copy changed, so it is seen red, and on standard-test.yml,
# where it is green only if it finds a pin with copies at all.
pin_copies() {
  awk 'match($0, /^ +[A-Z][A-Z0-9_]*_(VERSION|SHA256): /) { k = $1; sub(/:$/, "", k); print k, substr($0, RLENGTH + 1) }' "$1"
}
pins_differ() { pin_copies "$1" | sort -u | awk '{ print $1 }' | uniq -d | tr '\n' ' '; }
planted=$(mktemp)
printf '%s\n' 'jobs:' '  a:' '    env:' '      TOOL_VERSION: 1.0.0' '      TOOL_SHA256: aaaa' \
  '  b:' '    env:' '      TOOL_VERSION: 1.0.0' '      TOOL_SHA256: aaab' >"$planted"
differ=$(pins_differ "$planted")
rm -f "$planted"
if [ "$differ" = "TOOL_SHA256 " ]; then
  pass "a pin whose copies differ is found"
else
  fail "a pin whose copies differ is found" "two copies of TOOL_SHA256, aaaa and aaab; found: '${differ}'"
fi
copied=$(pin_copies "$wf" | awk '{ print $1 }' | sort | uniq -d | tr '\n' ' ')
differ=$(pins_differ "$wf")
if [ -n "$copied" ] && [ -z "$differ" ]; then
  pass "every copy of a pin agrees: $copied"
else
  fail "every copy of a pin agrees" "pins with copies: '${copied}'; copies that differ: '${differ}'"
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

# script-tests and go-lib-scripts together run every suite of tests/run.sh but changes, content, docs
# and writes, which each have a job of their own name, with Go or with the tools they read, that runs it;
# so no suite is left unrun.
for own in changes content docs writes; do
  if awk -v job="  $own:" -v run="bash tests/run.sh $own" '$0 == job {s = 1; next} s && /^  [a-z-]+:$/ {exit} s && index($0, run) {found = 1} END {exit !found}' "$wf"; then
    pass "the $own job runs the $own suite"
  else
    fail "the $own job runs the $own suite" "no job '$own' in $wf runs 'bash tests/run.sh $own'"
  fi
done
suites=$(for d in tests/*/lib.sh; do basename "$(dirname "$d")"; done | grep -vx -e changes -e content -e docs -e writes | sort | tr '\n' ' ')
ran=$(for job in script-tests go-lib-scripts; do
  awk -v job="  $job:" '$0 == job {s = 1} s && /for suite in / {sub(/.*for suite in /, ""); sub(/; do.*/, ""); print; exit}' "$wf"
done | tr ' ' '\n' | grep -v '^$' | sort | tr '\n' ' ')
if [ "$suites" = "$ran" ]; then
  pass "script-tests runs every suite"
else
  fail "script-tests runs every suite" "suites: $suites; script-tests and go-lib-scripts: $ran"
fi

echo "$fails failed"
[ "$fails" = 0 ]
