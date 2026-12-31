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
# test-counts-fixtures name every fixture, verdict needs every job, every copy of a pin agrees, every
# suite of tests/ is run by one job, or in shares that are each run by one, and every case of a suite in
# shares is in one of them.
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
    PROOF=$(jq -r '.proof // false' "$f") \
    DRAIN_NEEDS_LABEL=$(jq -r '.["drain-needs-label"] // ""' "$f") \
    API_BUDGET=$(jq -r '.["api-budget"] // ""' "$f") \
    EVENT_NAME=$(jq -r '.event.name // ""' "$f") \
    EVENT_ACTION=$(jq -r '.event.action // ""' "$f") \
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
verdict_needs() { # $1 the workflow: prints each job its verdict needs
  awk '/^  verdict:$/ {v = 1} v && /^    needs: \[/ {print; exit}' "$1" |
    sed -E 's/.*\[(.*)\].*/\1/' | tr -d ' ' | tr ',' '\n'
}
needs=$(verdict_needs "$wf" | sort | tr '\n' ' ')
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

# Every tests/<suite>/lib.sh is run by one job that verdict needs, and by one alone: no suite is left
# unrun, and none runs twice. A suite may be in shares instead (tests/cases.sh), 1/<n> to <n>/<n>, each run by
# one job that verdict needs, and by one alone. suite_jobs <workflow> prints "<suite> <job>", with the share
# after it if there is one, for each suite a step of a job runs. The step's whole run: is one of these two, with
# nothing before, after or around it:
#   run: bash tests/run.sh <suite>, or <suite> <k>/<n>, with nothing before bash but one NAME=value
#   run: | and the loop of script-tests, line for line, from its red=0 to its [ "$red" = 0 ]
# A suite does not count where its job has a continue-on-error:, whatever its value, or where its step has
# a key other than name, id, env, timeout-minutes, run, shell: bash and an if: of always() or
# ${{ always() }} or ${{ !cancelled() }}; where a defaults: names another shell than bash, or anything
# else; or where the step's dash is not at six spaces below steps:, since its keys are then not read.
# suites_wrong <workflow> <folder of the suites> prints a line for each suite that is wrong. It is seen
# red on copies of standard-test.yml with one thing changed, and on a folder with one more suite.
suite_jobs() {
  awk '
    function endstep(  i, n, word, cmd) {
      if (instep && !off && runs == 1) {
        if (run ~ /^([A-Za-z_][A-Za-z0-9_]*=("[^"]*"|[A-Za-z0-9_$.\/-]*) )?bash tests\/run\.sh [a-z-]+( [0-9]+\/[0-9]+)?$/ && lines == 0) {
          cmd = run; sub(/^.*bash tests\/run\.sh /, "", cmd); kept[++m] = cmd
        } else if (run == "|" && lines == 5 && line[1] == "          red=0" && line[2] ~ /^          for suite in [a-z -]+; do$/ &&
          line[3] == "            bash tests/run.sh \"$suite\" || red=1" && line[4] == "          done" && line[5] == "          [ \"$red\" = 0 ]") {
          n = split(line[2], word, /[ ;]+/)
          for (i = 5; i < n; i++) kept[++m] = word[i]
        }
      }
      instep = off = runs = inrun = lines = 0; run = ""
    }
    function endjob(  i, n, word) {
      endstep()
      if (!joboff && !alloff) for (i = 1; i <= m; i++) { n = split(kept[i], word, " "); print word[1], job (n > 1 ? " " word[2] : "") }
      joboff = insteps = indefaults = m = 0
    }
    /^["\047]?defaults/ { alloff = 1 }
    /^jobs:/ { in_jobs = 1; next }
    !in_jobs || /^ *$/ { next }
    inrun && /^         / { line[++lines] = $0; next }
    /^ *#/ { next }
    /^  [A-Za-z_][A-Za-z0-9_-]*:$/ { endjob(); job = $1; sub(/:$/, "", job); next }
    /^    [^ ]/ {
      endstep()
      insteps = $0 == "    steps:"
      indefaults = $0 == "    defaults:"
      if (/^    ["\047]?(continue-on-error|defaults)/ && !indefaults) joboff = 1
      next
    }
    indefaults && $0 != "      run:" && $0 != "        shell: bash" { joboff = 1 }
    !insteps { next }
    /^      - / { endstep(); instep = 1 }
    /^      - |^        [^ ]/ {
      key = substr($0, 9); inrun = 0
      if (key ~ /^run: /) { run = substr(key, 6); runs++; inrun = 1 }
      else if (key !~ /^(name|id|timeout-minutes): / && key !~ /^env:/ && key != "shell: bash" && key !~ /^if: (always\(\)|\$\{\{ (always|!cancelled)\(\) \}\})$/) off = 1
    }
    END { endjob() }
  ' "$1"
}
suites_wrong() {
  local d
  {
    for d in "$2"/*/lib.sh; do echo "suite $(basename "$(dirname "$d")")"; done
    verdict_needs "$1" | sed 's/^/need /'
    suite_jobs "$1" | sed 's/^/run /'
  } | awk '
    $1 == "suite" { suite[$2] = 1 }
    $1 == "need" { need[$2] = 1 }
    $1 == "run" && ($3 in need) {
      jobs[$2] = jobs[$2] (runs[$2]++ ? " and " : "") $3
      if ($4 == "") { whole[$2] = 1; next }
      split($4, kn, "/")
      if ($2 in of && of[$2] != kn[2]) mixed[$2] = 1
      of[$2] = kn[2]
      by[$2, kn[1]] = by[$2, kn[1]] (dealt[$2, kn[1]]++ ? " and " : "") $3
    }
    END {
      for (s in suite) if (!runs[s]) print s ": run by no job that verdict needs"
      for (s in runs) if (runs[s] > 1 && !(s in of)) print s ": run by " jobs[s]
      for (s in runs) if (runs[s] && !(s in suite)) print s ": run by " jobs[s] ", and no suite of tests/"
      for (s in of) {
        if (s in whole) { print s ": run whole and in shares, by " jobs[s]; continue }
        if (s in mixed) { print s ": in shares of more than one number, by " jobs[s]; continue }
        for (k = 1; k <= of[s]; k++) {
          if (!dealt[s, k]) print s ": the share " k "/" of[s] " is run by no job that verdict needs"
          if (dealt[s, k] > 1) print s ": the share " k "/" of[s] " is run by " by[s, k]
        }
      }
    }' | sort
}
# cases_wrong <workflow> <a repository's root> prints a line for each case of a suite in shares that is not in
# exactly one of the shares that jobs of verdict's needs run. The cases are the suite's files that plant a break;
# what a share holds is what tests/cases.sh lists for it, from the list it runs.
cases_wrong() {
  local suite share f
  { verdict_needs "$1" | sed 's/^/need /'; suite_jobs "$1" | sed 's/^/run /'; } |
    awk '$1 == "need" { need[$2] = 1 } $1 == "run" && $4 != "" && ($3 in need) { print $2, $4 }' >"$planted/shares"
  cut -d' ' -f1 "$planted/shares" | sort -u | while read -r suite; do
    {
      grep -l '^break_file=' "$2/tests/$suite"/*.sh | while read -r f; do echo "case $(basename "$f" .sh)"; done
      awk -v s="$suite" '$1 == s { print $2 }' "$planted/shares" | while read -r share; do
        bash "$2/tests/$suite/lib.sh" "$share" list </dev/null 2>/dev/null | sed "s|^|in |; s|$| $share|"
      done
    } | awk -v s="$suite" '
      $1 == "case" { cases[$2] = 1 }
      $1 == "in" { held[$2] = held[$2] (n[$2]++ ? " and " : "") $3 }
      END {
        for (c in cases) if (!n[c]) print s ": the case " c " is in no share that is run"
        for (c in cases) if (n[c] > 1) print s ": the case " c " is in the shares " held[c]
      }'
  done | sort
}
planted=$(mktemp -d)
mkdir "$planted/tests"
for d in tests/*/lib.sh; do
  mkdir "$planted/tests/$(basename "$(dirname "$d")")"
  : >"$planted/$d"
done
planted_suite() { # $1 what is planted, $2 the workflow, $3 the folder of the suites, $4 the line that must be there
  local wrong
  wrong=$(suites_wrong "$2" "$3")
  if grep -qxF -- "$4" <<<"$wrong"; then
    pass "$1 is found: $4"
  else
    fail "$1 is found" "want the line '$4', got: '$(tr '\n' '|' <<<"$wrong")'"
  fi
}
sed -E '/^ *for suite in /s/ golden( |;)/\1/' "$wf" >"$planted/gone.yml"
planted_suite "a suite taken out of its job" "$planted/gone.yml" tests "golden: run by no job that verdict needs"
sed '/^ *for suite in verdict /s/ verdict / verdict golden /' "$wf" >"$planted/twice.yml"
planted_suite "a suite in two jobs" "$planted/twice.yml" tests "golden: run by script-tests and go-preset-scripts"
sed '/^    needs: \[/s/, go-preset-scripts//' "$wf" >"$planted/not-needed.yml"
planted_suite "a suite whose job verdict does not need" "$planted/not-needed.yml" tests "golden: run by no job that verdict needs"
sed 's/^\( *bash tests\/run\.sh .*\) || red=1$/\1 || true/' "$wf" >"$planted/swallowed.yml"
planted_suite "a suite whose red its job swallows" "$planted/swallowed.yml" tests "golden: run by no job that verdict needs"
for before in 'echo ' 'true || ' '! ' ': ' 'red=1; '; do
  BEFORE=$before awk '/^        run: bash tests\/run\.sh changes$/ { sub(/bash/, ENVIRON["BEFORE"] "bash") } { print }' "$wf" >"$planted/before.yml"
  planted_suite "a suite with '$before' before its command" "$planted/before.yml" tests "changes: run by no job that verdict needs"
done
planted_key() { # $1 job or step, $2 a line of its keys: prints the workflow with it on go-preset-scripts, or on its suites' step
  WHERE=$1 KEY=$2 awk '
    { print }
    /^  [a-z][a-z-]*:$/ { mine = $1 == "go-preset-scripts:"; if (mine && ENVIRON["WHERE"] == "job") print "    " ENVIRON["KEY"] }
    mine && /^      - name: tests\/run\.sh, each suite$/ && ENVIRON["WHERE"] == "step" { print "        " ENVIRON["KEY"] }' "$wf"
}
planted_key step 'continue-on-error: true' >"$planted/step-continues.yml"
planted_suite "a suite whose step has continue-on-error" "$planted/step-continues.yml" tests "golden: run by no job that verdict needs"
planted_key job 'continue-on-error: true' >"$planted/job-continues.yml"
planted_suite "a suite whose job has continue-on-error" "$planted/job-continues.yml" tests "golden: run by no job that verdict needs"
planted_key step "if: github.event_name == 'push'" >"$planted/step-if.yml"
planted_suite "a suite whose step an if: can skip" "$planted/step-if.yml" tests "golden: run by no job that verdict needs"
# shellcheck disable=SC2016 # an expression of GitHub's, not of the shell
planted_key step 'if: ${{ !cancelled() }}' >"$planted/step-runs.yml"
wrong=$(suites_wrong "$planted/step-runs.yml" tests)
if [ -z "$wrong" ] && ! cmp -s "$wf" "$planted/step-runs.yml"; then
  pass "a suite whose step's if: is !cancelled() counts as run"
else
  fail "a suite whose step's if: is !cancelled() counts as run" "want no line and a changed copy, got: '$(tr '\n' '|' <<<"$wrong")'"
fi
around() { # $1 the lines above the command of the suite changes, $2 those below: prints the workflow with a run: | of them all
  ABOVE=$1 BELOW=$2 awk '
    /^        run: bash tests\/run\.sh changes$/ {
      print "        run: |"
      if (ENVIRON["ABOVE"] != "") print ENVIRON["ABOVE"]
      print "          bash tests/run.sh changes"
      if (ENVIRON["BELOW"] != "") print ENVIRON["BELOW"]
      next
    }
    { print }' "$wf"
}
planted_around() { # $1 what is around it, $2 and $3 as around's
  around "$2" "$3" >"$planted/around.yml"
  if ! grep -qx '          bash tests/run.sh changes' "$planted/around.yml"; then
    fail "a suite $1 is found" "nothing was planted"
    return
  fi
  planted_suite "a suite $1" "$planted/around.yml" tests "changes: run by no job that verdict needs"
}
planted_around "with set +e above it and a true below" '          set +e' '          true'
planted_around "in an if that is false" '          if false; then' '          fi'
# shellcheck disable=SC1003 # a backslash at the end of a line, as text
planted_around "below a true || \\" '          true || \' ''
planted_around "in a heredoc" "          cat <<'TEXT'" '          TEXT'
planted_around "with a line below it" '' '          echo done'
sed '/^        run: bash tests\/run\.sh changes$/a\
\          || true' "$wf" >"$planted/folded.yml"
planted_suite "a suite whose command goes on in the next line" "$planted/folded.yml" tests "changes: run by no job that verdict needs"
in_presets() { # $1 a line of the job go-preset-scripts, $2 what stands in its place: prints the workflow so
  FROM=$1 TO=$2 awk '
    /^  [a-z][a-z-]*:$/ { mine = $1 == "go-preset-scripts:" }
    mine && $0 == ENVIRON["FROM"] { print ENVIRON["TO"]; next }
    { print }' "$wf"
}
in_presets '          red=0' $'          set +e\n          red=0' >"$planted/loop-above.yml"
planted_suite "a loop with a line above it" "$planted/loop-above.yml" tests "golden: run by no job that verdict needs"
# shellcheck disable=SC2016 # the loop's own text
in_presets '          [ "$red" = 0 ]' $'          [ "$red" = 0 ]\n          true' >"$planted/loop-below.yml"
planted_suite "a loop with a line below it" "$planted/loop-below.yml" tests "golden: run by no job that verdict needs"
in_presets '        shell: bash' '        shell: bash -n {0}' >"$planted/step-shell.yml"
planted_suite "a suite whose step has a shell: of its own" "$planted/step-shell.yml" tests "golden: run by no job that verdict needs"
in_presets '    steps:' $'    defaults:\n      run:\n        shell: bash -n {0}\n    steps:' >"$planted/job-shell.yml"
planted_suite "a suite whose job has a shell: of its own" "$planted/job-shell.yml" tests "golden: run by no job that verdict needs"
awk '
  /^  [a-z][a-z-]*:$/ { mine = $1 == "go-preset-scripts:"; insteps = 0 }
  mine && insteps && /^      / { $0 = "  " $0 }
  { print }
  mine && /^        - name: tests\/run\.sh, each suite$/ { print "          if: false" }
  mine && /^    steps:$/ { insteps = 1 }' "$wf" >"$planted/dash.yml"
planted_suite "a suite whose step's dash is at eight spaces, with an if: false" "$planted/dash.yml" tests "golden: run by no job that verdict needs"
mkdir "$planted/tests/new-suite"
: >"$planted/tests/new-suite/lib.sh"
planted_suite "a new suite that no job runs" "$wf" "$planted/tests" "new-suite: run by no job that verdict needs"

# A suite in shares: go-lib's is, in go-lib-scripts and go-lib-scripts-2.
second='        run: bash tests/run.sh go-lib 2/2'
in_second() { # $1 what stands in place of the second share's run: line
  FROM=$second TO=$1 awk '$0 == ENVIRON["FROM"] { print ENVIRON["TO"]; next } { print }' "$wf"
}
in_second '        run: "true"' >"$planted/share-gone.yml"
planted_suite "a share that no job runs" "$planted/share-gone.yml" tests "go-lib: the share 2/2 is run by no job that verdict needs"
sed '/^    needs: \[/s/, go-lib-scripts-2//' "$wf" >"$planted/share-not-needed.yml"
planted_suite "a share whose job verdict does not need" "$planted/share-not-needed.yml" tests "go-lib: the share 2/2 is run by no job that verdict needs"
in_second '        run: bash tests/run.sh go-lib 1/2' >"$planted/share-twice.yml"
planted_suite "a share in two jobs" "$planted/share-twice.yml" tests "go-lib: the share 1/2 is run by go-lib-scripts and go-lib-scripts-2"
in_second '        run: bash tests/run.sh go-lib' >"$planted/share-whole.yml"
planted_suite "a suite run whole beside its share" "$planted/share-whole.yml" tests "go-lib: run whole and in shares, by go-lib-scripts and go-lib-scripts-2"
in_second '        run: bash tests/run.sh go-lib 2/3' >"$planted/share-mixed.yml"
planted_suite "shares of more than one number" "$planted/share-mixed.yml" tests "go-lib: in shares of more than one number, by go-lib-scripts and go-lib-scripts-2"
in_second "$second list" >"$planted/share-listed.yml"
planted_suite "a share that is listed and not run" "$planted/share-listed.yml" tests "go-lib: the share 2/2 is run by no job that verdict needs"

# A small repository with a go-lib suite of five cases and the runner as it is: what each share runs.
small=$planted/small
mkdir -p "$small/tests/go-lib" "$small/docs"
cp tests/run.sh tests/git-env.sh tests/cases.sh "$small/tests/"
cp tests/go-lib/lib.sh "$small/tests/go-lib/"
echo green >"$small/docs/colour"
# shellcheck disable=SC2016 # the cases' own text
echo 'colour() { grep -q green "$CI/docs/colour" || fail "not green"; }' >"$small/tests/go-lib/some-common.sh"
for c in one two three four five; do
  # shellcheck disable=SC2016 # the cases' own text
  printf '%s\n' '. "$suite_dir/some-common.sh"' 'check() { colour; }' break_file=docs/colour break_from=green break_to=red >"$small/tests/go-lib/$c.sh"
done
ran() { # $@ run.sh's arguments after the suite: prints the cases that ran green, in one line
  bash "$small/tests/run.sh" go-lib "$@" 2>&1 | awk '$1 == "ok" { print $2 }' | sort | tr '\n' ' '
}
got="$(ran 1/2)| $(ran 2/2)| $(ran)| $(ran two)"
want='five one two | four three | five four one three two | two '
if [ "$got" = "$want" ]; then
  pass "two shares run each case once, and no share runs them all"
else
  fail "two shares run each case once, and no share runs them all" "want '$want', got '$got'"
fi
for share in 0/2 3/2 1/0 1/ /2 a/2 1/2/2 6/6; do
  status=0
  says=$(bash "$small/tests/run.sh" go-lib "$share" 2>&1) || status=$?
  if [ "$status" = 1 ] && grep -qE "^(no share $share: |the share $share holds no case of 5$)" <<<"$says"; then
    pass "the share $share is refused"
  else
    fail "the share $share is refused" "exit $status: $(tr '\n' '|' <<<"$says")"
  fi
done
planted_case() { # $1 what is planted, $2 the workflow, $3 the line that must be there
  local wrong
  wrong=$(cases_wrong "$2" "$small")
  if grep -qxF -- "$3" <<<"$wrong"; then
    pass "$1 is found: $3"
  else
    fail "$1 is found" "want the line '$3', got: '$(tr '\n' '|' <<<"$wrong")'"
  fi
}
wrong=$(cases_wrong "$wf" "$small")
if [ -z "$wrong" ]; then
  pass "the small suite's cases are each in one share"
else
  fail "the small suite's cases are each in one share" "$(tr '\n' '|' <<<"$wrong")"
fi
planted_case "a case of a share that no job runs" "$planted/share-gone.yml" "go-lib: the case four is in no share that is run"
planted_case "a case in two jobs" "$planted/share-twice.yml" "go-lib: the case one is in the shares 1/2 and 1/2"
# The runner deals the first case to no share.
awk '{ if (sub(/i % n\)\) -eq \$\(\(k - 1\)\)/, "i % n)) -eq $((k - 1)) ] \\&\\& [ \"$i\" -gt 0")) changed = 1; print } END { exit !changed }' \
  tests/cases.sh >"$small/tests/cases.sh" || fail "a case the runner deals to no share" "nothing was planted"
planted_case "a case the runner deals to no share" "$wf" "go-lib: the case five is in no share that is run"

wrong=$(suites_wrong "$wf" tests)
if [ -z "$wrong" ]; then
  pass "every suite is run by one job that verdict needs, whole or in shares"
else
  fail "every suite is run by one job that verdict needs, whole or in shares" "$(tr '\n' '|' <<<"$wrong")"
fi
wrong=$(cases_wrong "$wf" .)
if [ -n "$(suite_jobs "$wf" | awk '$3 != ""')" ] && [ -z "$wrong" ]; then
  pass "every case of a suite in shares is in one of them"
else
  fail "every case of a suite in shares is in one of them" "$(tr '\n' '|' <<<"$wrong")"
fi
rm -rf "$planted"

echo "$fails failed"
[ "$fails" = 0 ]
