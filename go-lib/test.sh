#!/usr/bin/env bash
# One test job's run: go test -json over the job's packages of each module (or the repository's task,
# when the task setting names one), stopped at the job's own deadline, then go test's own timeout
# line. Its page: docs/go-lib.md, "The 10-minute job budget" and "Variables each job hands to the repository's task".
#
# In (environment): JOB (the job's name, for the messages), LABEL ("<test-timeout> × <scale> on
# <runner>"), TIMEOUT (go test -timeout, already scaled), MINUTES (the job's timeout-minutes),
# JOB_START (the epoch second the job started), CI_PKGS, MODULES (JSON list), RACE (true or false),
# TAGS, RUN, COUNT, TASK, CI_TEST_JSON (where the events go), POLL (seconds between deadline checks); PART
# and PARTS, set for a job of a domain split by parts=N, which part.sh runs (its own settings are there).
# A packed job of split's (PACKED, with its SHARES) runs there too.
# The CI_* variables of the page are exported for the task.
# Out: the go test -json events in CI_TEST_JSON, status=<exit status> to $GITHUB_OUTPUT, and exit 1
# when the job ran out of time or go test hit its -timeout. The counts are actions/test-counts'.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/lib.sh
. "$here/lib.sh"
# shellcheck source=go-lib/part.sh
. "$here/part.sh"

: "${JOB:=unit}" "${MINUTES:=15}" "${TIMEOUT:=600s}" "${LABEL:=10m × 1 on ubuntu-latest}"
: "${CI_TEST_JSON:=${RUNNER_TEMP:-/tmp}/go-lib-test.json}"
: >"$CI_TEST_JSON"
# The job's deadline: two minutes short of timeout-minutes from the job's start, so go-lib stops the
# tests and says why before the runner cancels the job with no reason line.
deadline=$((${JOB_START:-$(date +%s)} + MINUTES * 60 - 120))
CI_JOB_DEADLINE=$(rfc3339 "$deadline")
CI_TEST_TIMEOUT=$TIMEOUT
export CI_TEST_JSON CI_JOB_DEADLINE CI_TEST_TIMEOUT CI_PKGS="${CI_PKGS:-}"
echo "go-lib: $JOB: go test -timeout $TIMEOUT ($LABEL), job deadline $CI_JOB_DEADLINE"

run_go() {
  local m mods pkgs status=0 ran=0
  echo "go-lib: $JOB: bash $BASH_VERSION, $(jq --version)"
  mods=$(json_lines "${MODULES:-[\".\"]}") || {
    echo "::error title=go-lib::$JOB: jq did not read modules ${MODULES:-} as a list of strings, so no test ran"
    return 1
  }
  local args=(test -json "-count=${COUNT:-1}" -shuffle=on -timeout "$TIMEOUT")
  [ "${RACE:-false}" = true ] && args+=(-race)
  [ -n "${TAGS:-}" ] && args+=(-tags "$TAGS")
  [ -n "${RUN:-}" ] && args+=(-run "$RUN")
  if [ "${PARTS:-1}" -gt 1 ] || [ "${PACKED:-false}" = true ]; then
    run_parts "$mods" "${args[@]}"
    return
  fi
  while IFS= read -r m; do
    # An empty list reads as one empty line.
    [ -n "$m" ] || continue
    pkgs=$(module_pkgs "$m")
    [ -n "$pkgs" ] || continue
    ran=$((ran + 1))
    echo "go-lib: $JOB: module $m: go ${args[*]} $pkgs"
    # shellcheck disable=SC2086 # pkgs is a list of ./paths, none with a space
    (cd "$m" && go "${args[@]}" $pkgs) >>"$CI_TEST_JSON" || status=1
  done <<<"$mods"
  if [ "$ran" -eq 0 ]; then
    echo "::error title=go-lib::$JOB: no module had a package to test (modules ${MODULES:-[\".\"]}, packages ${CI_PKGS:-./...}), so no test ran"
    return 1
  fi
  return "$status"
}

run_task() {
  local mods
  if [ "${PARTS:-1}" -gt 1 ] || [ "${PACKED:-false}" = true ]; then
    mods=$(json_lines "${MODULES:-[\".\"]}") || {
      echo "::error title=go-lib::$JOB: jq did not read modules ${MODULES:-} as a list of strings, so no test ran"
      return 1
    }
    run_parts "$mods"
    return
  fi
  task_cmd
}

# task_cmd runs the repository's task with CI_PKGS as it is.
task_cmd() {
  local cmd
  cmd=$(tool task '') || {
    echo "::error title=go-lib::unit: task $TASK: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod"
    return 1
  }
  echo "go-lib: $JOB: $cmd $TASK (its go test -json events go to CI_TEST_JSON)"
  if holds_fuzz; then
    echo "go-lib: $JOB: what the task prints is held back in this run. Run it in a checkout: task $TASK"
    # shellcheck disable=SC2086 # cmd is a command and its arguments
    GITHUB_STEP_SUMMARY=/dev/null $cmd "$TASK" >/dev/null 2>&1
    return
  fi
  # shellcheck disable=SC2086 # cmd is a command and its arguments
  $cmd "$TASK"
}

# stop_tree stops a background job and everything it started: its process group on Linux and macOS
# (set -m gives each background job its own), its process tree on Windows.
stop_tree() {
  case ${OSTYPE:-} in
  msys* | cygwin*)
    taskkill //F //T //PID "$(cat "/proc/$1/winpid")" >/dev/null 2>&1 || kill "$1" 2>/dev/null
    ;;
  *)
    kill -TERM -- "-$1" 2>/dev/null || kill -TERM "$1" 2>/dev/null
    (sleep 10 && kill -KILL -- "-$1") >/dev/null 2>&1 &
    ;;
  esac
}

# In a run that holds output back, go's stderr goes to a file first: it names no package to judge it by.
held=
if holds_fuzz && [ -z "${TASK:-}" ]; then
  held=$(mktemp "${RUNNER_TEMP:-/tmp}/go-lib-stderr.XXXXXX") || held=/dev/null
fi
set -m
if [ -n "${TASK:-}" ]; then
  run_task &
elif [ -n "$held" ]; then
  run_go 2>>"$held" &
else
  run_go &
fi
pid=$!
timed_out=false
while kill -0 "$pid" 2>/dev/null; do
  if [ "$(date +%s)" -ge "$deadline" ]; then
    timed_out=true
    stop_tree "$pid"
    break
  fi
  sleep "${POLL:-5}"
done
# No 2>/dev/null: bash says here how a job died.
wait "$pid"
status=$?
[ "$status" -le 1 ] || echo "::error title=go-lib::$JOB: the test run ended with status $status, which neither go test nor go-lib answers"
set +m

# Shown only when no fuzz target is among the tests that ran; what jq cannot tell is held back.
if [ -n "$held" ]; then
  fuzzed=$(jq -R -n 'any(inputs | fromjson? | select(type == "object"); .Test // "" | tostring | startswith("Fuzz"))' "$CI_TEST_JSON" | tr -d '\r')
  if [ "$fuzzed" = false ] && [ "$held" != /dev/null ]; then
    cat "$held" >&2
  else
    echo "go-lib: $JOB: what go wrote to stderr is held back in this run. To see it, run the tests in a checkout."
  fi
  [ "$held" = /dev/null ] || rm -f "$held"
fi

if $timed_out; then
  hold=false
  ! holds_fuzz || hold=true
  running=$(jq -R -n -r --argjson hold "$hold" "$name_defs"'[inputs | fromjson? | select(type == "object" and .Package != null and .Test == null)]
    | group_by(.Package)
    | map(select(any(.Action == "start") and (any(.Action == "pass" or .Action == "fail" or .Action == "skip") | not)) | .[0].Package | if $hold then pkg else . end)
    | unique | join(" ")' "$CI_TEST_JSON" 2>/dev/null | tr -d '\r')
  summary "unit: deadline: $JOB ran out of job time (${MINUTES}m): ${running:-${CI_PKGS:-./...}}"
  red "unit: deadline: $JOB ran out of job time (${MINUTES}m): ${running:-${CI_PKGS:-./...}}"
fi

# The exit status goes to actions/test-counts, the job's next step, which judges the events: a
# non-zero exit is red there even when every package reads green. Here, go test's own timeout alone.
echo "status=$status" >>"${GITHUB_OUTPUT:-/dev/stdout}"
bash "$here/deadline.sh"
