#!/usr/bin/env bash
# go-flake-hunt's plan and gate. Its page: docs/go-flake-hunt.md.
#
# bash flake-hunt.sh (the plan): checks the settings, reads the tests to hunt (the test setting, or
# the names the find-task prints, one per line) and writes the hunt's jobs: shards of them on each
# system of systems, each running the tests count times in at most minutes minutes. No test to hunt
# is a plan of no job, and green: a scheduled caller whose find-task finds nothing runs nothing.
# With TASK the repository's own task is what each job runs, once: no pattern is named, and a setting
# the task would never see (race, tags, a count, modules) is refused.
#   In (environment): TEST, FIND_TASK, TASK, COUNT, SHARDS, SYSTEMS (JSON list), RACE, MINUTES, PACKAGES,
#   TAGS, MODULES (JSON list, read with TASK alone), PREPARE, CLEANUP, SHA, TARGET_REPOSITORY, TARGET_REF,
#   SELF_REPOSITORY (github.repository).
#   Out: run={"hunt": true or false}, hunt (a JSON list of {runner, shard, minutes, timeout, label,
#   race}), tests (the go test -run pattern, empty when no job runs or a task does) to $GITHUB_OUTPUT; exit 1 with
#   "go-flake-hunt: refused: <why>" when a setting is refused.
#
# MODE=gate bash flake-hunt.sh: one result for the call. Red when the plan was not green, or when it named
# hunt jobs and they were not all green; green when every planned job was, or none was planned.
#   In: RUN (the plan's run object), NEEDS (toJSON(needs)). Out: gate=success or failure.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-flake-hunt: refused: $*"; }

if [ "${MODE:-plan}" = gate ]; then
  needs=${NEEDS:-} run=${RUN:-}
  [ -n "$needs" ] || needs='{}'
  [ -n "$run" ] || run='{}'
  plan=$(jq -r '.plan.result // "missing"' <<<"$needs") || plan=unreadable
  hunt=$(jq -r '.hunt.result // "missing"' <<<"$needs") || hunt=unreadable
  huntm=$(jq -r '.["hunt-macos"].result // "missing"' <<<"$needs") || huntm=unreadable
  if [ "$plan" != success ]; then
    out gate failure
    summary "gate: plan: $plan, so no hunt ran"
    red "gate: plan: $plan, so no hunt ran"
  fi
  if [ "$(jq -r '(.hunt // false) or (.["hunt-macos"] // false)' <<<"$run")" != true ]; then
    out gate success
    echo "go-flake-hunt: gate: no test to hunt, so no job ran: green"
    exit 0
  fi
  # A half with no rows is skipped and is not red; a half with rows must be green.
  if [ "$(jq -r '(.hunt // false)' <<<"$run")" = true ] && [ "$hunt" != success ]; then
    out gate failure
    summary "gate: hunt: $hunt: the failing jobs above name each test and system"
    red "gate: hunt: $hunt: the failing jobs above name each test and system"
  fi
  if [ "$(jq -r '(.["hunt-macos"] // false)' <<<"$run")" = true ] && [ "$huntm" != success ]; then
    out gate failure
    summary "gate: hunt-macos: $huntm: the failing jobs above name each test and system"
    red "gate: hunt-macos: $huntm: the failing jobs above name each test and system"
  fi
  out gate success
  echo "go-flake-hunt: gate: every hunt job green"
  exit 0
fi

# The runners the standard uses: go-lib's and go-nightly's os-pr and os-extra, and nothing else.
standard='["ubuntu-latest", "windows-latest", "macos-latest", "macos-15-intel", "ubuntu-24.04-arm", "windows-11-arm"]'
# The go race detector has no windows/arm64 port: race is off there, and the plan says so.
norace='windows-11-arm'

# target-repository and target-ref are this repository's canary's alone: anywhere else a green hunt
# could be another repository's tree.
if [ -n "${TARGET_REPOSITORY:-}${TARGET_REF:-}" ] && [ "${SELF_REPOSITORY:-}" != birdtable/ci ]; then
  refuse "target-repository is only for birdtable/ci's own canary"
fi
[ -z "${SHA:-}" ] || [[ $SHA =~ ^[0-9a-f]{40}$ ]] || refuse "sha is not a full commit sha"

count=${COUNT:-1} shards=${SHARDS:-1} minutes=${MINUTES:-10} race=${RACE:-false}
[[ $count =~ ^[1-9][0-9]{0,3}$ ]] && [ "$count" -le 1000 ] || refuse "count is not a whole number from 1 to 1000"
[[ $shards =~ ^([1-9]|10)$ ]] || refuse "shards is not a whole number from 1 to 10"
[[ $minutes =~ ^([4-9]|10)$ ]] || refuse "minutes is not a whole number from 4 to 10: a hunt job has 10 minutes at most"
case $race in true | false) ;; *) refuse "race is not true or false" ;; esac
[[ ${TAGS:-} =~ ^[A-Za-z0-9_.,]*$ ]] || refuse "tags is not a comma-separated list of build tags"

systems=$(json_lines "${SYSTEMS:-[\"ubuntu-latest\"]}") || refuse "systems is not a JSON list of runner labels"
[ -n "$systems" ] || refuse "systems is empty"
while IFS= read -r s; do
  jq -e --arg s "$s" 'index($s) != null' <<<"$standard" >/dev/null ||
    refuse "systems names $s, which is not a runner the standard uses: $(jq -r 'join(", ")' <<<"$standard")"
done <<<"$systems"
[ "$(sort <<<"$systems" | uniq -d)" = '' ] || refuse "systems names a runner twice"
n=$(($(wc -l <<<"$systems") * shards))
[ "$n" -le 20 ] || refuse "systems × shards is $n jobs; a hunt has 20 at most"

inside() { # $1 a path: a file of the repository, by a relative path that stays inside it
  case $1 in /* | ../* | */../* | */.. | .. | *\\*) return 1 ;; esac
  [ -f "$1" ]
}
for p in ${PACKAGES:-}; do
  case /${p#./}/ in */../*) refuse "packages names $p, which is not a package path inside the repository" ;; esac
  [[ $p =~ ^\./[A-Za-z0-9_./-]*$ ]] || refuse "packages names $p, which is not a ./ package path"
done
[ -z "${PREPARE:-}" ] || inside "$PREPARE" || refuse "prepare $PREPARE is not a file of the repository"
[ -z "${CLEANUP:-}" ] || inside "$CLEANUP" || refuse "cleanup $CLEANUP is not a file of the repository"

[ -n "${TEST:-}" ] && [ -n "${FIND_TASK:-}" ] && refuse "test and find-task are both set: name the tests one way"
[ -n "${TASK:-}" ] && [ -n "${TEST:-}${FIND_TASK:-}" ] && refuse "${TEST:+test}${FIND_TASK:+find-task} and task are both set: name the tests one way"
case ${TEST:-} in *$'\n'* | *$'\r'*) refuse "test is more than one line: it is one go test -run pattern" ;; esac
test=${TEST:-}
[ "${#test}" -le 500 ] || refuse "test is over 500 characters"

# A task runs go test itself, once in each job, from the repository's root: a setting go-lib would hand
# to its own go test reaches no test there, so it is refused by name and never dropped.
times=", $count times"
if [ -n "${TASK:-}" ]; then
  [[ $TASK =~ ^[A-Za-z0-9_][A-Za-z0-9_:./-]*$ ]] || refuse "task is not a task's name"
  [ "$race" = false ] || refuse "race is set with task: the task runs go test itself, so -race is the task's to set"
  [ -z "${TAGS:-}" ] || refuse "tags is set with task: the task runs go test itself, so -tags is the task's to set"
  [ "$count" = 100 ] || refuse "count is $count with task: a task runs once in each job, so leave count out; shards runs it in more jobs"
  modules=${MODULES:-'["."]'}
  [ "$(jq -c . <<<"$modules" 2>/dev/null)" = '["."]' ] || refuse "modules is $modules with task: a task runs once, from the repository's root, so it enters its modules itself"
  times=
fi

tests=${TEST:-} from="test"
if [ -n "${FIND_TASK:-}" ]; then
  [[ $FIND_TASK =~ ^[A-Za-z0-9_][A-Za-z0-9_:./-]*$ ]] || refuse "find-task is not a task's name"
  cmd=$(tool task '') || refuse "find-task: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod"
  found=${RUNNER_TEMP:-/tmp}/go-flake-hunt-found.txt
  echo "go-flake-hunt: $cmd --silent $FIND_TASK"
  # shellcheck disable=SC2086 # cmd is a command and its arguments
  $cmd --silent "$FIND_TASK" >"$found" || refuse "find-task $FIND_TASK failed: its output is above"
  names=$(tr -d '\r' <"$found" | grep -v '^[[:space:]]*$' | sort -u)
  if [ -n "$names" ]; then
    bad_name=$(grep -vE '^(Test|Example|Fuzz)[A-Za-z0-9_]*$' <<<"$names" | head -1)
    [ -z "$bad_name" ] || refuse "find-task $FIND_TASK printed '$bad_name', which is not a test's name: it prints one name a line and nothing else"
    [ "$(wc -l <<<"$names")" -le 100 ] || refuse "find-task $FIND_TASK printed over 100 tests; a hunt takes 100 at most"
    tests="^($(paste -sd'|' - <<<"$names"))\$"
  fi
  from="find-task $FIND_TASK"
fi

if [ -z "$tests${TASK:-}" ]; then
  out run '{"hunt":false,"hunt-macos":false}'
  out hunt '[]'
  out hunt-by-os '{"macos":[],"other":[]}'
  out max-parallel "${MACOS_MAX_PARALLEL:-2}"
  out tests ''
  echo "go-flake-hunt: $from named no test to hunt, so no job runs"
  summary "go-flake-hunt: $from named no test to hunt, so no job runs"
  exit 0
fi

timeout=$(((minutes - 3) * 60))s
hunt=$(while IFS= read -r s; do
  r=$race
  [ "$s" = "$norace" ] && r=false
  for ((i = 1; i <= shards; i++)); do
    jq -n -c --arg runner "$s" --argjson shard "$i" --argjson minutes "$minutes" --arg timeout "$timeout" \
      --arg label "$timeout × 1 on $s$times" --argjson race "$r" \
      '{runner: $runner, shard: $shard, minutes: $minutes, timeout: $timeout, label: $label, race: $race}'
  done
done <<<"$systems" | jq -s -c '.')
[ "$race" = true ] && grep -qxF "$norace" <<<"$systems" && echo "go-flake-hunt: race is off on $norace: the race detector has no windows/arm64 port"
# macos-max-parallel: at most that many macOS runners at once; strategy.max-parallel bounds one job, so the
# macOS rows run in hunt-macos and the others in hunt. Each half runs only when it has rows.
mmp=${MACOS_MAX_PARALLEL:-2}
[[ $mmp =~ ^[1-9][0-9]*$ ]] || refuse "macos-max-parallel is '$mmp', which is not a whole number of 1 or more"
mac=$(while IFS= read -r s; do
  if is_macos "$s"; then printf '%s\n' "$s"; fi
done <<<"$systems")
hunt_by_os=$(jq -c --arg mac "$mac" '($mac | split("\n")) as $m
  | {macos: [.[] | select(.runner | IN($m[]))], other: [.[] | select(.runner | IN($m[]) | not)]}' <<<"$hunt")
out run "$(jq -c '{hunt: (.other != []), "hunt-macos": (.macos != [])}' <<<"$hunt_by_os")"
out hunt "$hunt"
out hunt-by-os "$hunt_by_os"
out max-parallel "$mmp"
out tests "$tests"
if [ -n "${TASK:-}" ]; then
  echo "go-flake-hunt: task $TASK, once in each of $n jobs (packages: ${PACKAGES:-all})"
  exit 0
fi
echo "go-flake-hunt: $tests, $count times in each of $n jobs (packages: ${PACKAGES:-all}), from $from"
