#!/usr/bin/env bash
# go-lib's plan: from the changes action's outputs and go-lib's settings, each job's matrix, each test
# job's timeout-minutes, and one "run" object saying which jobs run. Every job's if: reads "run", and so
# does gate, so a job is expected to run exactly when its if: is true. Its page: docs/go-lib.md.
#
# In (environment): the changes outputs SKIP, FULL, TEST, STATIC, DOCS, DEPS, API_ON, DOMAINS,
# RACE_PARTS, OS, TARGETS, LIVE; the settings UNIT, RACE, API (the setting), CHECKS_OS, TEST_TIMEOUT,
# DEADLINE_SCALE, RUN, HUNT_OS, LEAKS (the setting secrets-range), TARGET_REPOSITORY, LEG_SCRIPT (settings.sh
# checked it: an object of runner -> script); TASK (the setting task); PARTS (the changes output domain-parts:
# an object of domain -> its number of parts); COUNT (go-nightly's count: 1 to 3); EVENT (github.event_name);
# and go-nightly.yml's NIGHTLY
# (true in its plan alone), MOVED (moved.sh's answer), SCAN_ONLY, FUZZTIME (a Go duration, or off) and
# INTEL (runners.sh's intel: false takes no Intel legs, true takes them on an unmoved main too); and
# FUZZ_MINUTES (the fuzz job's timeout-minutes, 60 when unset; settings.sh checked it); and
# CHECKS, the changes output checks, read for the extra-checks entries that name paths; and GRAGAS (the
# setting: off, advisory or blocking).
# Out ($GITHUB_OUTPUT): run (JSON object of job -> true/false, the jobs gate reads), and the matrices
# unit, legs, report (Intel macOS legs, report-only), race, static, targets, hunt and live (JSON lists of
# objects); with NIGHTLY, also fuzz and cache (cache-write's entries: runner, scope, the reader job
# whose cache entry it writes, and race), legs-by-os, race-by-os, extra-by-os and cache-by-os (each list split
# into macos and other), max-parallel (the macOS chain's cap, MACOS_MAX_PARALLEL, go-nightly's macos-max-parallel),
# and run names fuzz, cache-write and the macOS chain's os-leg-macos, race-macos, extra-check-macos and cache-write-macos. A test job's entry carries runner, domain, minutes (its timeout-minutes), timeout (go
# test -timeout, scaled on macOS), label ("<test-timeout> × <scale> on <runner>", the deadline
# line's) and race; an os leg's entry carries script too, the first of its runner's legs only, when
# leg-script names that runner. A domain PARTS names has that many unit, os-leg, report and race entries
# in place of one, each with part and parts (part 1 alone keeps script), and run then names parts, the job
# that checks them; parts-id is this plan's own mark on their records' artifacts.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# go-lib's Linux runner: its runner input (RUNNER), ubuntu-latest when unset, as go-nightly leaves it.
linux=${RUNNER:-ubuntu-latest}
base_secs=$(dur_secs "${TEST_TIMEOUT:-10m}")
scale=${DEADLINE_SCALE:-1}

# raced says whether $1, a runner, can run -race: Go has no race detector for windows/arm64.
raced() { case $1 in windows-*arm*) return 1 ;; *) return 0 ;; esac; }

# leg_scripts: leg-script's object, runner -> the caller's script its first os leg runs.
leg_scripts=${LEG_SCRIPT:-}
[ -n "$leg_scripts" ] || leg_scripts='{}'

# entry prints one test job's matrix entry: $1 runner, $2 domain, $3 whether a unit job or os leg runs
# under -race (default false), $4 the script an os leg runs after its suite (default none: no key).
entry() {
  local runner=$1 secs=$base_secs k=1 under=${3:-false} script=${4:-}
  raced "$runner" || under=false
  if is_macos "$runner"; then
    k=$scale
    secs=$(scaled_secs "$base_secs" "$k")
  fi
  jq -n -c --arg runner "$runner" --arg domain "$2" --argjson minutes "$(job_minutes "$base_secs" "$scale" "$runner")" \
    --arg timeout "${secs}s" --arg label "${TEST_TIMEOUT:-10m} × $k on $runner" --argjson race "$under" \
    --arg script "$script" \
    '{runner: $runner, domain: $domain, minutes: $minutes, timeout: $timeout, label: $label, race: $race}
     + (if $script == "" then {} else {script: $script} end)'
}

parts=${PARTS:-}
[ -n "$parts" ] || parts='{}'

# go-nightly's count: each test runs that many times, shuffled, so 1, 2 or 3.
if [ "${NIGHTLY:-false}" = true ]; then
  [[ ${COUNT:-1} =~ ^[1-3]$ ]] || red "go-nightly: count is '${COUNT:-}', which is not 1, 2 or 3"
  [ -z "${TASK:-}" ] || [ "${COUNT:-1}" = 1 ] ||
    red "go-nightly: count is $COUNT and task is set: count needs go-lib's own go test, and a task runs its own"
fi

# split prints a test job's entry (the arguments are entry's), once for each part of its domain.
split() {
  local e
  e=$(entry "$@")
  jq -c --argjson parts "$parts" '($parts[.domain] // 1) as $n
    | if $n <= 1 then . else range(1; $n + 1) as $i | . + {part: $i, parts: $n} | if $i > 1 then del(.script) else . end end' <<<"$e"
}

list() { # newline-separated JSON objects -> a JSON list
  jq -s -c '.' <<<"${1:-}"
}

# split_plan: split.sh's plan, runner -> {by, jobs}, for each runner whose system split names.
split_plan=${SPLIT_PLAN:-}
[ -n "$split_plan" ] || split_plan='{}'

# legs_of prints runner $1's test job entries, one a line: split's jobs for it when its plan has any,
# else one a domain of the run, each split by its parts. $2 and $3 are entry's race and script; the
# script goes on the first entry alone. A job of split's that names its packages carries them (pkgs),
# and a packed one its part, parts, shares and packed as split.sh gave them.
legs_of() {
  local r=$1 under=${2:-false} script=${3:-} jobs j d e
  jobs=$(jq -c --arg r "$r" '.[$r].jobs // [] | .[]' <<<"$split_plan")
  if [ -z "$jobs" ]; then
    for d in $domains; do
      split "$r" "$d" "$under" "$script"
      script=''
    done
    return
  fi
  while IFS= read -r j; do
    [ -n "$j" ] || continue
    d=$(jq -r '.domain' <<<"$j" | tr -d '\r')
    if jq -e 'has("pkgs")' >/dev/null <<<"$j"; then
      e=$(entry "$r" "$d" "$under" "$script")
      jq -c --argjson j "$j" '. + ($j | del(.domain, .weight))
        | if .packed or (.parts // 1) <= 1 then .
          else range(1; .parts + 1) as $i | . + {part: $i} | if $i > 1 then del(.script) else . end end' <<<"$e"
    else
      split "$r" "$d" "$under" "$script"
    fi
    script=''
  done <<<"$jobs"
}

domains=$(json_lines "${DOMAINS:-[]}")
race_parts=$(json_lines "${RACE_PARTS:-[]}")
os=$(json_lines "${OS:-[]}")
# ubuntu-latest in checks-os, or in an extra check's systems, is the Linux runner: the runner input.
checks_os=$(json_lines "${CHECKS_OS:-[\"$linux\"]}" | awk -v l="$linux" '{ if ($0 == "ubuntu-latest") $0 = l } NF && !seen[$0]++')
targets=$(json_lines "${TARGETS:-[]}")

unit='' legs='' report='' race='' static='' tgt='' hunt='' live='' extra=''
test_on=false
[ "${TEST:-false}" = true ] && [ -n "$domains" ] && test_on=true
# race: legs runs the unit job and each leg under -race, in place of the race jobs; all does the legs
# and the race jobs on every runner.
unit_race=false leg_race=false
case ${RACE:-linux} in
legs) unit_race=true leg_race=true ;;
all) leg_race=true ;;
esac
if $test_on; then
  # unit: false drops the unit job alone, for a caller whose own jobs run its tests on Linux.
  if [ "${UNIT:-true}" = true ]; then
    unit="$(legs_of "$linux" "$unit_race")$nl"
  fi
  # Each runner of os but the Linux one the unit job runs on is a leg, over the same domains. An Intel
  # macOS runner's legs are report-only: the os-report job runs them and prints them, and gate, which
  # does not need that job, never reads them.
  for r in $os; do
    # ubuntu-latest in os is the Linux runner, the runner input when it names another: no second Linux leg.
    { [ "$r" = "$linux" ] || [ "$r" = ubuntu-latest ]; } && continue
    if is_intel_macos "$r"; then
      # A nightly that takes no Intel legs (runners.sh) has the runner here for race: all alone.
      [ "${INTEL:-true}" = true ] || continue
      report="$report$(legs_of "$r")$nl"
      summary "os: $r is report-only: its legs run in os-report and are printed, and gate does not read them"
      echo "go-lib: os: $r is report-only"
      continue
    fi
    # leg-script's script for this runner goes on its first leg alone, so it runs once per run.
    script=$(jq -r --arg r "$r" '.[$r] // ""' <<<"$leg_scripts")
    legs="$legs$(legs_of "$r" "$leg_race" "$script")$nl"
  done
  race_os=$linux
  [ "${RACE:-linux}" = all ] && race_os=$(printf '%s\n%s' "$linux" "$os" | awk -v l="$linux" 'NF && ($0 == l || $0 != "ubuntu-latest") && !seen[$0]++')
  if [ "${RACE:-linux}" != off ] && [ "${RACE:-linux}" != legs ]; then
    for r in $race_os; do
      raced "$r" || continue
      for d in $race_parts; do race="$race$(split "$r" "$d")$nl"; done
    done
  fi
fi
if [ "${STATIC:-false}" = true ]; then
  for r in $checks_os; do
    for d in $domains; do static="$static$(jq -n -c --arg runner "$r" --arg domain "$d" '{runner: $runner, domain: $domain}')$nl"; done
  done
fi
# gragas: the repository's rule checks run once, on the first system of checks-os, whenever changes
# found a file beyond the changelog, .changes and images (skip is false): a rulebook reads documents
# too, so a pull request of documents alone runs it. gragas: off runs none.
gragas=''
if [ "${GRAGAS:-advisory}" != off ] && [ "${SKIP:-false}" != true ]; then
  gragas=$(jq -n -c --arg runner "$(head -n 1 <<<"$checks_os")" '{runner: $runner}')$nl
fi
# live runs on Linux over the whole of each module, with the live build tags, after prepare.
[ "${LIVE:-false}" = true ] && live=$(entry "$linux" live)$nl
for t in $targets; do tgt="$tgt$(jq -n -c --arg target "$t" '{target: $target}')$nl"; done

# extra-checks: one job per task and system. An entry without paths runs on every run that reaches
# code, whatever domains it reaches: the task is the repository's own, and go-lib does not know what
# it reads. An entry with paths runs when the changes action switched its check on: a changed file
# matched, or the run is not narrowed (every push, tag and schedule). A check that changes does not
# name runs too. Its minutes, the limit of the check's own step, are the entry's timeout, else 10, whatever test-timeout and
# deadline-scale are; its job-minutes, the job's timeout-minutes, are extra_checks' to set. ubuntu-latest is the runner input, so a task on both is one job, planned once:
# settings.sh refuses the two when their timeouts differ.
checks=${CHECKS:-}
[ -n "$checks" ] || checks='{}'
test_said=false planned=$nl
[ "${TEST:-false}" = true ] && test_said=true
while IFS=$'\t' read -r task r minutes job_minutes rep; do
  [ -n "$task" ] || continue
  [ "$r" = ubuntu-latest ] && r=$linux
  case $planned in *"$nl$task $r ${rep:-0}$nl"*) continue ;; esac
  planned="$planned$task $r ${rep:-0}$nl"
  extra="$extra$(entry "$r" extra-check |
    jq -c --arg task "$task" --argjson minutes "$minutes" --argjson job "$job_minutes" --argjson rep "${rep:-0}" '. + {task: $task, minutes: $minutes, "job-minutes": $job, rep: $rep}')$nl"
done < <(extra_checks "${EXTRA_CHECKS:-[]}" |
  jq -r --argjson test "$test_said" --argjson checks "$checks" '.[]
    | select(if .paths == [] then $test else $checks["extra-check:" + .task] != false end)
    | "\(.task)\t\(.runner)\t\(.minutes)\t\(.["job-minutes"])\t\(.rep)"' | tr -d '\r')

nonempty() { [ -n "$1" ] && echo true || echo false; }
on() { [ "${1:-false}" = true ] && echo true || echo false; }
# leaks scans the commits a pull request or a push brings, whatever changes answered: a secret in a
# file that reaches no code is still out. Any other event brings no range of its own, and a canary
# run (TARGET_REPOSITORY) tests a tree this run's event does not describe.
leaks=false
if [ "${LEAKS:-true}" = true ] && [ -z "${TARGET_REPOSITORY:-}" ]; then
  case ${EVENT:-} in pull_request | push) leaks=true ;; esac
fi
run=$(jq -n -c \
  --argjson unit "$(nonempty "$unit")" \
  --argjson legs "$(nonempty "$legs")" \
  --argjson race "$(nonempty "$race")" \
  --argjson static "$(nonempty "$static")" \
  --argjson targets "$(nonempty "$tgt")" \
  --argjson full "$(on "${FULL:-}")" \
  --argjson deps "$(on "${DEPS:-}")" \
  --argjson docs "$(on "${DOCS:-}")" \
  --argjson api "$( [ "${API_ON:-false}" = true ] && [ "${API:-true}" = true ] && echo true || echo false)" \
  --argjson live "$(nonempty "$live")" \
  --argjson leaks "$leaks" \
  --argjson extra "$(nonempty "$extra")" \
  --argjson gragas "$(nonempty "$gragas")" \
  '{unit: $unit, "os-leg": $legs, race: $race, parts: false, static: $static, "build-matrix": $targets,
    "workflow-lint": $full, deps: $deps, docs: $docs, api: $api, live: $live, leaks: $leaks, "extra-check": $extra,
    gragas: $gragas, hunt: false}')

# go-nightly.yml: the vulnerability scan runs every night; fuzz runs on Linux beside the tests; and
# cache-write warms and writes the cache entry of each test job a pull request runs (unit on Linux, an
# os-leg on each other runner, Intel macOS aside, and race), under that job's scope. An unmoved main
# runs the scan alone. Its run object holds the nightly's own jobs alone, since its gate reads
# every key as a job among its needs.
fuzz='' cache=''
if [ "${NIGHTLY:-false}" = true ]; then
  if $test_on && [ "${FUZZTIME:-off}" != off ]; then
    fuzz=$(jq -n -c --arg runner "$linux" --arg fuzztime "$FUZZTIME" --argjson minutes "${FUZZ_MINUTES:-60}" \
      '{runner: $runner, domain: "fuzz", minutes: $minutes, fuzztime: $fuzztime}')$nl
  fi
  if $test_on; then
    # rules.sh reads the scopes from these cache_entry lines: each scope is a plain word here.
    cache_entry() { jq -n -c --arg runner "$1" --arg scope "$2" --arg race "$3" '{runner: $runner, scope: $scope, race: $race}'; }
    cache="$(cache_entry "$linux" unit false)$nl"
    for r in $os; do
      { [ "$r" = "$linux" ] || is_intel_macos "$r"; } && continue
      cache="$cache$(cache_entry "$r" os-leg false)$nl"
    done
    if [ -n "$race" ]; then
      for r in $(jq -r '.runner' <<<"$race" | awk 'NF && !seen[$0]++'); do
        cache="$cache$(cache_entry "$r" race true)$nl"
      done
    fi
  fi
  run=$(jq -c --argjson fuzz "$(nonempty "$fuzz")" --argjson cache "$(nonempty "$cache")" \
    '.deps = true | .fuzz = $fuzz | .["cache-write"] = $cache
      | with_entries(select(.key | IN("unit", "os-leg", "race", "parts", "live", "extra-check", "fuzz", "deps", "cache-write")))' <<<"$run")
  if [ "${MOVED:-true}" != true ]; then
    run=$(jq -c 'map_values(false) | .deps = true' <<<"$run")
    unit='' legs='' race='' static='' tgt='' live='' extra='' fuzz='' cache=''
    # The Intel legs' day comes once a week, so they run on it whether main has moved or not.
    also=''
    [ "${INTEL:-}" = true ] && [ "${SCAN_ONLY:-false}" != true ] || report=''
    [ -z "$report" ] || also=', and the Intel legs, whose run this is'
    if [ "${SCAN_ONLY:-false}" = true ]; then
      summary "plan: scan-only: the vulnerability scan alone"
      echo "go-lib: plan: scan-only: deps alone"
    else
      summary "plan: main has not moved since the last night that tested it: the vulnerability scan alone$also"
      echo "go-lib: plan: main has not moved: deps alone$also"
    fi
  fi
  # macos-max-parallel: one night holds at most that many macOS runners at once, across all its jobs,
  # so it leaves the organization's other macOS runners to other work. strategy.max-parallel bounds one
  # job, so the macOS rows of os-leg, race, extra-check and cache-write run in jobs of their own (their
  # steps word for word, which rules.sh holds), and the macOS jobs run one after another: deps-leg-macos,
  # cache-write-macos, os-leg-macos, race-macos, extra-check-macos, os-report, each capped. legs-by-os, race-by-os,
  # extra-by-os and cache-by-os split the rows; legs and race stay whole for the parts check.
  [[ ${MACOS_MAX_PARALLEL:-2} =~ ^[1-9][0-9]*$ ]] ||
    red "go-nightly: macos-max-parallel is '${MACOS_MAX_PARALLEL:-}', which is not a whole number of 1 or more"
  max_parallel=${MACOS_MAX_PARALLEL:-2}
  # by_os: a matrix's rows on macOS (is_macos says which labels are) and the rest.
  by_os() {
    local r mac=''
    while IFS= read -r r; do
      if is_macos "$r"; then mac="$mac$r$nl"; fi
    done < <(jq -r '.runner' <<<"$1" | tr -d '\r')
    jq -s -c --arg mac "$mac" '($mac | split("\n")) as $m
      | {macos: [.[] | select(.runner | IN($m[]))], other: [.[] | select(.runner | IN($m[]) | not)]}' <<<"$1"
  }
  legs_by_os=$(by_os "$legs")
  race_by_os=$(by_os "$race")
  extra_by_os=$(by_os "$extra")
  cache_by_os=$(by_os "$cache")
  # With cgo: true and vuln-goos, deps' scan is one leg for each system on that system's own runner,
  # moved or not: deps-leg holds linux and windows, deps-leg-macos darwin, in the macOS chain.
  vuln_rows=''
  if [ "${VULN_CGO:-false}" = true ] && [ -n "${VULN_GOOS:-}" ]; then
    vuln_goos=$(json_lines "$VULN_GOOS") || red "go-nightly: vuln-goos is not a JSON list of strings"
    while IFS= read -r g; do
      case $g in
      linux) r=ubuntu-latest ;;
      darwin) r=macos-latest ;;
      windows) r=windows-latest ;;
      *) red "go-nightly: vuln-goos names '$g', which has no runner for a leg" ;;
      esac
      vuln_rows="$vuln_rows$(jq -n -c --arg goos "$g" --arg runner "$r" '{goos: $goos, runner: $runner}')$nl"
    done <<<"$vuln_goos"
  fi
  vuln_by_os=$(by_os "$vuln_rows")
  run=$(jq -c --argjson vuln "$vuln_by_os" '.["deps-leg"] = ($vuln.other != []) | .["deps-leg-macos"] = ($vuln.macos != [])' <<<"$run")
  # Each job runs when it ran before and has rows of its own.
  run=$(jq -c --argjson legs "$legs_by_os" --argjson race "$race_by_os" --argjson extra "$extra_by_os" --argjson cache "$cache_by_os" '
    def half($j; $l): .[$j + "-macos"] = (.[$j] and $l.macos != []) | .[$j] = (.[$j] and $l.other != []);
    half("os-leg"; $legs) | half("race"; $race) | half("extra-check"; $extra) | half("cache-write"; $cache)' <<<"$run")
fi

# A hunt runs its one test on its one system and nothing else: its verdict is red whatever happens.
if [ -n "${RUN:-}" ]; then
  hunt=$(entry "${HUNT_OS:-$linux}" hunt)$nl
  run=$(jq -c 'map_values(false) | .hunt = true' <<<"$run")
  unit='' legs='' report='' race='' static='' tgt='' live='' extra='' gragas=''
fi

# A domain in parts: the parts job checks that between them the parts ran every test once.
if [ -n "$(jq -r 'select(.parts) | .domain' <<<"$unit$legs$race")" ]; then
  run=$(jq -c '.parts = true' <<<"$run")
fi

# A pull request that tests code is scanned for known vulnerabilities whether or not it touched
# a dependency: a vulnerability in code the library already has is reached by the next code change.
# deps then runs its scan alone (vuln-only); a change to the dependencies runs all of deps.
vuln_only=false
if [ "${NIGHTLY:-false}" != true ] && [ -z "${RUN:-}" ] && [ "$test_said" = true ] && [ "${DEPS:-false}" != true ]; then
  run=$(jq -c '.deps = true' <<<"$run")
  vuln_only=true
fi
out vuln-only "$vuln_only"
out run "$run"
out parts-id "$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
out unit "$(list "$unit")"
out legs "$(list "$legs")"
out report "$(list "$report")"
out race "$(list "$race")"
out static "$(list "$static")"
out targets "$(list "$tgt")"
out hunt "$(list "$hunt")"
out live "$(list "$live")"
out extra "$(list "$extra")"
out gragas "$(list "$gragas")"
if [ "${NIGHTLY:-false}" = true ]; then
  out fuzz "$(list "$fuzz")"
  out cache "$(list "$cache")"
  out legs-by-os "$legs_by_os"
  out race-by-os "$race_by_os"
  out extra-by-os "$extra_by_os"
  out cache-by-os "$cache_by_os"
  out vuln-by-os "$vuln_by_os"
  out max-parallel "$max_parallel"
fi
echo "go-lib: plan: $run"
