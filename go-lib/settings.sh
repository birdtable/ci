#!/usr/bin/env bash
# go-lib's own settings, checked in the changes job before anything else runs, so a wrong value is one
# red line and not a job that misbehaves later. Its page: docs/go-lib.md, "Settings" and "Failure
# messages". The selection settings are the changes action's to check.
#
# In (environment): SELF_REPOSITORY (github.repository), TARGET_REPOSITORY, TARGET_REF, MODULES,
# LINT_MODULES, LINT_NEW_FROM_REV, LINT_GOOS, LINT_TASK, VULN_GOOS, NO_TEST_PACKAGES, PACKAGE_LINE, ALLOWED_SKIPS, OS_PR, OS_LABEL,
# MACOS (these two read for leg-script's runners), OS_EXTRA, UNIT, FUZZTIME, FUZZ_MINUTES,
# ONLY_IF_MOVED, SCAN_ONLY (these five go-nightly.yml's), CHECKS_OS, RACE, LINT_SCOPE, GRAGAS, CACHE, DRAFT, API, API_NEXT,
# PROOF_FROM_LABEL, TEST_TIMEOUT, DEADLINE_SCALE, LIVE_TAGS, PREPARE, CLEANUP, NODE_VERSION, NODE_VERSION_FILE, LEG_SCRIPT, SPLIT, RUN, COUNT, HUNT_OS, UNTIL, TODAY (YYYY-MM-DD, the run's date).
# PREPARE, CLEANUP and LEG_SCRIPT's scripts are checked against the working directory, the caller's checkout.
# CI_BASE (a pull request's base commit, else empty), BASE_REF (its branch) and DOMAINS_FILE tell a head
# cut before the repository's move from a missing file.
# Out: exit 1 with one "go-lib: refused: ..." line on the first wrong value.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-lib: refused: $*"; }

# target-repository and target-ref are this repository's canary's alone: anywhere else a verdict could
# be green on another repository's tree.
if [ -n "${TARGET_REPOSITORY:-}${TARGET_REF:-}" ] && [ "${SELF_REPOSITORY:-}" != birdtable/ci ]; then
  refuse "target-repository is only for birdtable/ci's own canary"
fi
# canary-visibility too: anywhere else a run could claim a visibility its repository lacks.
if [ "${SELF_REPOSITORY:-}" != birdtable/ci ] && [ -n "${CANARY_VISIBILITY:-}" ]; then
  refuse "canary-visibility is only for birdtable/ci's own canary"
fi

one_of() { # $1 setting, $2 value, $3... allowed
  local name=$1 v=$2 a
  shift 2
  for a in "$@"; do [ "$v" = "$a" ] && return 0; done
  refuse "$name is not one of $*"
}
one_of race "${RACE:-linux}" linux all legs off
one_of unit "${UNIT:-true}" true false
one_of lint-scope "${LINT_SCOPE:-changed}" changed all
[[ ${LINT_NEW_FROM_REV:-} =~ ^([0-9a-f]{40})?$ ]] || refuse "lint-new-from-rev is not a full commit sha"
one_of gragas "${GRAGAS:-advisory}" off advisory blocking
one_of cache "${CACHE:-read}" read off
[ -z "${CANARY_VISIBILITY:-}" ] || one_of canary-visibility "$CANARY_VISIBILITY" public private internal
# runner: one runs-on label, the Linux runner of every job that names no system; max-jobs: a whole number
# of legs at once, 0 for no cap, at most a matrix's 256. changes runs on runner, so in a call a label no
# runner carries leaves the run queued and never reaches this check (docs/go-lib.md, "Runner and legs at
# once"); it holds for a run of settings.sh on its own, before split.sh and plan.sh read RUNNER.
[[ ${RUNNER:-ubuntu-latest} =~ ^[A-Za-z0-9._-]+$ ]] || refuse "runner is '${RUNNER:-}', which is not a runs-on label"
[[ ${MAX_JOBS:-0} =~ ^[0-9]+$ ]] && [ "${MAX_JOBS:-0}" -le 256 ] || refuse "max-jobs is '${MAX_JOBS:-}', which is not a whole number from 0 to 256"
one_of draft "${DRAFT:-public-text}" public-text full
one_of api "${API:-true}" true false
[[ ${API_NEXT:-} =~ ^(([A-Za-z0-9._-]+/)*v[0-9]+\.[0-9]+\.[0-9]+)?$ ]] || refuse "api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0"
one_of proof-from-label "${PROOF_FROM_LABEL:-false}" true false
one_of only-if-moved "${ONLY_IF_MOVED:-true}" true false
one_of scan-only "${SCAN_ONLY:-false}" true false
if [ -n "${FUZZTIME:-}" ] && [ "$FUZZTIME" != off ]; then
  { dur_secs "$FUZZTIME" >/dev/null && [ "$(dur_secs "$FUZZTIME")" -gt 0 ]; } ||
    refuse "fuzztime is not off or a Go duration of h, m and s, such as 1m"
fi
# fuzz-minutes: the fuzz job's timeout-minutes. Under 10, set-up leaves no time to fuzz; 180 bounds what a night can hold.
[[ ${FUZZ_MINUTES:-60} =~ ^[1-9][0-9]{1,2}$ ]] && [ "${FUZZ_MINUTES:-60}" -le 180 ] ||
  refuse "fuzz-minutes is '${FUZZ_MINUTES:-}', which is not a whole number from 10 to 180"

# modules-from: the folders the caller names by a go.work, a file or a glob, resolved here (in its checkout),
# so that every later job reads the one list, as it reads a literal modules. Both set is one red line.
if [ -n "${MODULES_FROM:-}" ]; then
  [ -z "${MODULES:-}" ] || refuse "modules and modules-from are both set: set one"
  if ! MODULES=$(MODULES_FROM=$MODULES_FROM bash "$(dirname "${BASH_SOURCE[0]}")/modules-from.sh"); then
    echo "$MODULES"
    exit 1
  fi
fi
MODULES=${MODULES:-[\".\"]}

for s in modules:MODULES os-pr:OS_PR os-label:OS_LABEL os-extra:OS_EXTRA checks-os:CHECKS_OS; do
  var=${s#*:}
  json_lines "${!var:-[]}" >/dev/null || refuse "${s%%:*} is not a JSON list of strings"
done
[ -n "$(json_lines "${CHECKS_OS:-[\"ubuntu-latest\"]}")" ] || refuse "checks-os is empty"
if [ -n "${LINT_MODULES:-}" ]; then
  json_lines "$LINT_MODULES" >/dev/null || refuse "lint-modules is not a JSON list of strings"
  while IFS= read -r m; do
    grep -qxF -- "$m" < <(json_lines "${MODULES:-[\".\"]}") || refuse "lint-modules names $m, which modules does not list"
  done < <(json_lines "$LINT_MODULES")
fi
# lint-goos and vuln-goos: each a GOOS go knows, each once. The list is go tool dist list's systems at
# Go 1.27. $1 the setting's name, $2 its value, $3 what an unset value reads.
goos_setting() {
  local goos g known=" aix android darwin dragonfly freebsd illumos ios js linux netbsd openbsd plan9 solaris wasip1 windows "
  goos=$(json_lines "$2") || refuse "$1 is not a JSON list of strings"
  [ -n "$goos" ] || refuse "$1 is empty: leave it unset to $3"
  while IFS= read -r g; do
    case $known in
    *" $g "*) ;;
    *) refuse "$1 names '$g', which is not a GOOS go knows" ;;
    esac
  done <<<"$goos"
  [ "$(sort <<<"$goos" | uniq -d)" = "" ] || refuse "$1 names a GOOS twice"
}
[ -z "${LINT_GOOS:-}" ] || goos_setting lint-goos "$LINT_GOOS" "lint the runner's own system"
[ -z "${VULN_GOOS:-}" ] || goos_setting vuln-goos "$VULN_GOOS" "scan the runner's own system"
# go-nightly with cgo: true scans each system on its own runner, so a system with none is refused, never
# left out of the scan.
if [ "${NIGHTLY:-false}" = true ] && [ "${CGO:-false}" = true ] && [ -n "${VULN_GOOS:-}" ]; then
  while IFS= read -r g; do
    case $g in
    linux | darwin | windows) ;;
    *) refuse "vuln-goos names '$g', and with cgo: true each system is scanned on its own runner: linux, darwin or windows" ;;
    esac
  done < <(json_lines "$VULN_GOOS")
fi

# lint-task is one task's name, never a flag or a variable of the task runner, and replaces the
# golangci-lint step, so that step's own settings do not go with it.
if [ -n "${LINT_TASK:-}" ]; then
  [[ $LINT_TASK =~ ^[A-Za-z0-9_][A-Za-z0-9_:./-]*$ ]] || refuse "lint-task is not a task's name"
  [ -z "${LINT_MODULES:-}${LINT_GOOS:-}" ] ||
    refuse "lint-modules and lint-goos are the golangci-lint step's, which lint-task replaces"
fi

# extra-checks: the repository's own tasks, each its own job. A name is one task's, never a flag or a
# variable of the task runner; a timeout is the check's minutes, at most 10 (60 in go-nightly, the night's budget).
# A system an entry names is a label GitHub hosts (hosted-runners.txt), or one the call's own settings name:
# checks-os or runner, in go-nightly os-pr or os-extra. Any other is refused by its name: no runner has it,
# so its job would wait and never be red.
# paths are the globs of an entry a pull request runs only when it changes one of them: they go to the
# changes action as the whole-tree check "extra-check:<task>" (the extra-paths output).
if [ -n "${EXTRA_CHECKS:-}" ]; then
  if [ "${NIGHTLY:-false}" = true ]; then
    named=$(jq -n -c --argjson a "${OS_PR:-[]}" --argjson b "${OS_EXTRA:-[]}" '$a + $b') what='os-pr or os-extra' max=60 rep=repeat
  else
    named=$(jq -n -c --argjson a "${CHECKS_OS:-[]}" --arg r "${RUNNER:-ubuntu-latest}" '$a + [$r]') what='checks-os or runner' max=10 rep=
  fi
  allowed=$(jq -R -s -c --argjson named "$named" 'split("\n") | map(select(test("^[^#]"))) + $named' \
    "$(dirname "${BASH_SOURCE[0]}")/hosted-runners.txt")
  if jq -e 'type == "array" and any(.[] | objects; has("artifact"))' <<<"$EXTRA_CHECKS" >/dev/null 2>&1; then
    refuse "extra-checks holds artifact, which only content.yml takes"
  fi
  if jq -e 'type == "array" and any(.[] | objects; has("input-artifact") or has("input-sha256"))' <<<"$EXTRA_CHECKS" >/dev/null 2>&1; then
    refuse "extra-checks holds input-artifact or input-sha256, which only content.yml takes"
  fi
  # A setting of another shape names no label here: extra_checks_refusal says what is wrong with it.
  stranger=$(jq -r --argjson os "$allowed" '[.[] | objects | .systems | arrays | .[] | strings] - $os | first // empty | @json' \
    <<<"$EXTRA_CHECKS" 2>/dev/null) || stranger=''
  [ -z "$stranger" ] ||
    refuse "extra-checks names the system $stranger, which is not a label GitHub hosts: only $what can name one that GitHub does not host"
  why=$(extra_checks_refusal "$EXTRA_CHECKS" "$allowed" "$what" "" "$max" "$rep") || refuse "$why"
  extra=$(extra_checks "$EXTRA_CHECKS")
  # ubuntu-latest in systems is the runner input, so a task on both is one job (plan.sh), with one timeout.
  # Its paths are one list already: extra_checks_refusal holds a task to that.
  linux=${RUNNER:-ubuntu-latest}
  parted=$(jq -r --arg l "$linux" '[.[] | select(.runner == "ubuntu-latest" or .runner == $l)] | group_by(.task)
    | map(select(map(.minutes) | unique | length > 1) | .[0].task) | first // empty' <<<"$extra" | tr -d '\r')
  [ -z "$parted" ] ||
    refuse "extra-checks gives $parted two timeouts on $linux: ubuntu-latest in systems is the runner input, so the two entries are one job"
  lines=$(jq -r '[.[] | .task as $t | .paths[] | "extra-check:\($t) \(.)"] | unique | .[]' <<<"$extra" | tr -d '\r')
  [ -z "$lines" ] || printf 'extra-paths<<EXTRA_PATHS\n%s\nEXTRA_PATHS\n' "$lines" >>"${GITHUB_OUTPUT:-/dev/stdout}"
fi

# no-test-packages: each entry is the import path of a package in one of the modules, found by the
# go.mod whose module path is its longest prefix, and a folder holding a .go file that is not a test.
# An import path holds no empty, . or .. element: go test never names one, so such an entry exempts nothing.
is_package() { # $1 an import path
  local m mp rel best='' dir=''
  case /$1/ in *//* | */./* | */../*) return 1 ;; esac
  while IFS= read -r m; do
    [ -f "$m/go.mod" ] || continue
    mp=$(awk '$1 == "module" { v = $2; gsub(/"/, "", v); print v; exit }' "$m/go.mod")
    [ -n "$mp" ] || continue
    if [ "$1" = "$mp" ]; then rel=''; elif [[ $1 == "$mp/"* ]]; then rel=${1#"$mp/"}; else continue; fi
    [ "${#mp}" -gt "${#best}" ] || continue
    best=$mp dir=$m${rel:+/$rel}
  done < <(json_lines "${MODULES:-[\".\"]}")
  [ -n "$dir" ] && [ -d "$dir" ] || return 1
  [ -n "$(find "$dir" -maxdepth 1 -type f -name '*.go' ! -name '*_test.go' -print -quit)" ]
}
if [ -n "${NO_TEST_PACKAGES:-}" ]; then
  json_lines "$NO_TEST_PACKAGES" >/dev/null || refuse "no-test-packages is not a JSON list of strings"
  while IFS= read -r p; do
    is_package "$p" || refuse "no-test-packages names $p, which is no package of modules"
  done < <(json_lines "$NO_TEST_PACKAGES")
fi

if [ -n "${PACKAGE_LINE:-}" ]; then
  jq -en --arg v "$PACKAGE_LINE" 'def secs: type == "number" and . > 0;
    $v | fromjson | secs or (type == "object" and length > 0 and all(.[]; secs))' >/dev/null 2>&1 ||
    refuse "package-line is not a number of seconds above 0, or a JSON object of such numbers"
fi

if [ -n "${ALLOWED_SKIPS:-}" ]; then
  jq -e 'type == "array" and all(.[]; type == "object" and keys == ["package", "system", "test", "why"]
      and all(.[]; type == "string" and . != "") and (.system | IN("linux", "darwin", "windows")))' >/dev/null 2>&1 <<<"$ALLOWED_SKIPS" ||
    refuse "allowed-skips is not a JSON list of {package, test, system, why} objects, system one of linux, darwin or windows"
fi

dur_secs "${TEST_TIMEOUT:-10m}" >/dev/null || refuse "test-timeout is not a Go duration of h, m and s, such as 10m"
[ "$(dur_secs "${TEST_TIMEOUT:-10m}")" -gt 0 ] || refuse "test-timeout is zero"
scale=${DEADLINE_SCALE:-1}
if ! [[ $scale =~ ^[0-9]+(\.[0-9]+)?$ ]] || ! awk -v k="$scale" 'BEGIN { exit !(k >= 1) }'; then
  refuse "deadline-scale is not a number of 1 or more"
fi

[[ ${LIVE_TAGS:-live} =~ ^[A-Za-z0-9_.]+(,[A-Za-z0-9_.]+)*$ ]] ||
  refuse "live-tags is not a comma-separated list of build tags"

# predates is red when $1, a file the call reads from this tree, is on the base and not here because the
# head was cut before the repository moved onto go-lib: the caller comes from the merge ref, the tree is
# the head's. The move is the base's first commit that wrote a call of go-lib.yml into a workflow.
predates() {
  local p=$1 base=${BASE_REF:-main} moves move
  [ -n "${CI_BASE:-}" ] && [ ! -f "$p" ] && git cat-file -e "$CI_BASE:$p" 2>/dev/null || return 0
  moves=$(git log --reverse --format=%H -Sbirdtable/ci/.github/workflows/go-lib.yml@ "$CI_BASE" -- .github/workflows)
  move=${moves%%$'\n'*}
  [ -z "$move" ] || git merge-base --is-ancestor "$move" HEAD ||
    red "go-lib: this pull request's tree predates the repository's move ($p is on $base, not here): merge $base into the branch"
}
# The two files no setting has to name: a head that deletes one of its own is not refused.
predates "${DOMAINS_FILE:-.github/ci/domains.txt}"
predates tools.lock

for s in prepare:PREPARE cleanup:CLEANUP; do
  var=${s#*:}
  p=${!var:-}
  [ -n "$p" ] || continue
  case $p in /* | ../* | */../* | *\\*) refuse "${s%%:*} script $p is not a path inside the repository" ;; esac
  predates "$p"
  [ -f "$p" ] || refuse "${s%%:*} script $p does not exist"
done
why=$(node_refusal "${NODE_VERSION:-}" "${NODE_VERSION_FILE:-}") || refuse "$why"

# leg-script: runner -> a script in the repository, run in that runner's first os leg. Only a runner
# with a gating leg: not the Linux runner (the unit job is not a leg) nor an Intel macOS one (report-only).
# And only a runner some run of this call can give an os leg, as the changes action builds os: os-pr,
# os-label (a ci:os pull request), os-extra of a night, and macos-latest unless macos is never. A key no run reaches (a typo,
# macos-latest beside macos: never with no os-label runner of that name) would never run its script.
if [ -n "${LEG_SCRIPT:-}" ]; then
  pairs=$(jq -r 'if type == "object" and all(.[]; type == "string") then to_entries[] | "\(.key)\t\(.value)" else error end' \
    <<<"$LEG_SCRIPT" 2>/dev/null) || refuse "leg-script is not a JSON object of runner to script"
  leg_runners=$(
    json_lines "${OS_PR:-[\"ubuntu-latest\", \"windows-latest\"]}"
    json_lines "${OS_LABEL:-[\"macos-latest\", \"windows-latest\"]}"
    [ "${MACOS:-always}" = never ] || echo macos-latest
    # A night also gives each runner of os-extra its leg (an Intel macOS one report-only, refused above).
    if [ "${NIGHTLY:-false}" = true ]; then json_lines "${OS_EXTRA:-[]}"; fi
  )
  while IFS=$'\t' read -r r script; do
    [ -n "$r" ] || continue
    script=${script%$'\r'}
    [[ $r =~ ^[A-Za-z0-9._-]+$ ]] || refuse "leg-script names $r, which is not a runner label"
    if [ "$r" = "${RUNNER:-ubuntu-latest}" ] || [ "$r" = ubuntu-latest ] || is_intel_macos "$r"; then
      refuse "leg-script names $r, which has no os leg that gate reads"
    fi
    grep -qxF -- "$r" <<<"$leg_runners" || refuse "leg-script names $r, which no os leg of this call runs on"
    case $script in '' | /* | ../* | */../* | *\\*) refuse "leg-script script $script is not a path inside the repository" ;; esac
    predates "$script"
    [ -f "$script" ] || refuse "leg-script script $script does not exist"
  done <<<"$pairs"
fi

# split: a system's test legs (the unit jobs on Linux, os-leg and os-report elsewhere) on a basis of
# its own. Each key is linux, macos, windows or * (every system not named); each value names its
# basis, by, and that basis's own keys alone. docs/go-lib.md, "split: a system's legs on a basis".
if [ -n "${SPLIT:-}" ]; then
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$SPLIT" || refuse "split is not a JSON object of system to basis"
  while IFS=$'\t' read -r sys spec; do
    [ -n "$sys" ] || continue
    case $sys in linux | macos | windows | '*') ;; *) refuse "split names '$sys', which is not linux, macos, windows or *" ;; esac
    by=$(jq -r 'if type == "object" and (.by | type) == "string" then .by else "" end' <<<"$spec" | tr -d '\r')
    case $by in
    domains) keys='["by","jobs"]' ;;
    time | size | packages) keys='["by","parts"]' ;;
    folders) keys='["by","groups"]' ;;
    '') refuse "split's $sys is not an object with by, its basis" ;;
    *) refuse "split's $sys has by '$by', which is not domains, time, size, packages or folders" ;;
    esac
    extra=$(jq -r --argjson k "$keys" '(keys - $k) | join(", ")' <<<"$spec" | tr -d '\r')
    [ -z "$extra" ] || refuse "split's $sys ($by) has a key $by does not take: $extra"
    case $by in
    time | size | packages)
      jq -e '.parts | type == "number" and . == floor and . >= 1 and . <= 20' >/dev/null <<<"$spec" ||
        refuse "split's $sys ($by) needs parts, a whole number from 1 to 20"
      ;;
    domains | folders)
      if [ "$by" = folders ]; then what=groups of=paths; else what=jobs of=domains; fi
      jq -e --arg w "$what" '($w == "jobs" and (has($w) | not)) or (.[$w] | type == "object" and length > 0 and all(to_entries[];
          (.key | test("\\A[A-Za-z0-9][A-Za-z0-9._-]*\\z")) and (.value | type == "array" and length > 0 and all(.[]; type == "string" and . != ""))))' \
        >/dev/null <<<"$spec" ||
        refuse "split's $sys ($by) needs $what, an object of job name ([A-Za-z0-9._-]) to a list of $of"
      ;;
    esac
    if [ "$by" = domains ] && jq -e 'has("jobs")' >/dev/null <<<"$spec"; then
      df=${DOMAINS_FILE:-.github/ci/domains.txt}
      [ -f "$df" ] || refuse "split's $sys (domains) groups domains into jobs, and there is no domains file $df"
      known=$(awk '!/^[ \t]*(#|$)/ { print $1 }' "$df" | tr -d '\r')
      while IFS= read -r d; do
        [ -n "$d" ] || continue
        grep -qxF -- "$d" <<<"$known" || refuse "split's $sys (domains) names the domain $d, which $df does not"
      done < <(jq -r '.jobs[][]' <<<"$spec" | tr -d '\r')
      twice=$(jq -r '[.jobs[][]] | group_by(.)[] | select(length > 1) | .[0]' <<<"$spec" | tr -d '\r')
      [ -z "$twice" ] || refuse "split's $sys (domains) puts the domain ${twice%%$'\n'*} in two jobs"
      # A domain no job holds runs alone under its own name, so no job may take that name.
      while IFS= read -r j; do
        [ -n "$j" ] || continue
        ! grep -qxF -- "$j" <<<"$known" ||
          refuse "split's $sys (domains) names a job $j, which is also a domain no job holds, so two jobs would be $j"
      done < <(jq -r '[.jobs[][]] as $g | .jobs | keys[] | select(. as $j | $g | index([$j]) | not)' <<<"$spec" | tr -d '\r')
    fi
    if [ "$by" = folders ]; then
      mods=$(json_lines "${MODULES:-[\".\"]}")
      while IFS= read -r p; do
        [ -n "$p" ] || continue
        case /$p/ in */../* | */./* | *//* | *\\*) refuse "split's $sys (folders) holds the path $p, which is not a path from the repository's root" ;; esac
        case $p in /* | ./*) refuse "split's $sys (folders) holds the path $p, which is not a path from the repository's root" ;; esac
        [ "$p" = ... ] && continue
        d=${p%/...}
        m=$(module_of "$d" "$mods")
        if [ "$m" = . ] && ! grep -qxF . <<<"$mods"; then
          refuse "split's $sys (folders) holds the path $p, which is in none of modules"
        fi
      done < <(jq -r '.groups[][]' <<<"$spec" | tr -d '\r')
    fi
  done < <(jq -r 'to_entries[] | "\(.key)\t\(.value | tojson)"' <<<"$SPLIT" | tr -d '\r')
fi

# A hunt: one test, many times, on one system, until a date.
if [ -n "${RUN:-}" ]; then
  [[ ${COUNT:-1} =~ ^[1-9][0-9]*$ ]] || refuse "count is not a whole number of 1 or more"
  [[ ${HUNT_OS:-ubuntu-latest} =~ ^[A-Za-z0-9._-]+$ ]] || refuse "hunt-os is not a runner label"
  if [ -n "${UNTIL:-}" ]; then
    [[ $UNTIL =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || refuse "until is not a date, YYYY-MM-DD"
    today=${TODAY:-$(date -u +%Y-%m-%d)}
    [[ $today > $UNTIL ]] && refuse "the hunt's until date $UNTIL has passed"
  fi
fi
# failure-log-days: the days a failed test job's go test -json events are kept. Empty: 3 in a repository
# that is not public, none in a public one, whose run serves its artifacts to anyone; there it may be 0 alone.
days=${FAILURE_LOG_DAYS:-}
if [ -n "$days" ]; then
  [[ $days =~ ^[0-9]+$ ]] && [ "$days" -le 90 ] || refuse "failure-log-days is '$days', which is not a whole number from 0 to 90"
  [ "${VISIBILITY:-public}" != public ] || [ "$days" -eq 0 ] ||
    refuse "failure-log-days is $days, but the repository is public: its run serves its artifacts to anyone"
  days=$((10#$days))
elif [ "${VISIBILITY:-public}" = public ]; then
  days=0
else
  days=3
fi
out failure-log-days "$days"
if [ "$days" = 0 ]; then echo "go-lib: a failed test job keeps no events"; else echo "go-lib: a failed test job keeps its events $days days"; fi
echo "modules=$(jq -c . <<<"$MODULES")" >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "go-lib: settings checked"
