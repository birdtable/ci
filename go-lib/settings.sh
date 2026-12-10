#!/usr/bin/env bash
# go-lib's own settings, checked in the changes job before anything else runs, so a wrong value is one
# red line and not a job that misbehaves later. Its page: docs/go-lib.md, "Settings" and "Failure
# messages". The selection settings are the changes action's to check.
#
# In (environment): SELF_REPOSITORY (github.repository), TARGET_REPOSITORY, TARGET_REF, MODULES,
# LINT_MODULES, LINT_NEW_FROM_REV, LINT_GOOS, LINT_TASK, VULN_GOOS, NO_TEST_PACKAGES, PACKAGE_LINE, ALLOWED_SKIPS, OS_PR, OS_LABEL,
# MACOS (these two read for leg-script's runners), OS_EXTRA, UNIT, FUZZTIME,
# ONLY_IF_MOVED (these three go-nightly.yml's), CHECKS_OS, RACE, LINT_SCOPE, GRAGAS, CACHE, DRAFT, API,
# PROOF_FROM_LABEL, TEST_TIMEOUT, DEADLINE_SCALE, LIVE_TAGS, PREPARE, CLEANUP, LEG_SCRIPT, RUN, COUNT, HUNT_OS, UNTIL, TODAY (YYYY-MM-DD, the run's date).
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
one_of draft "${DRAFT:-public-text}" public-text full
one_of api "${API:-true}" true false
one_of proof-from-label "${PROOF_FROM_LABEL:-false}" true false
one_of only-if-moved "${ONLY_IF_MOVED:-true}" true false
if [ -n "${FUZZTIME:-}" ] && [ "$FUZZTIME" != off ]; then
  { dur_secs "$FUZZTIME" >/dev/null && [ "$(dur_secs "$FUZZTIME")" -gt 0 ]; } ||
    refuse "fuzztime is not off or a Go duration of h, m and s, such as 1m"
fi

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

# lint-task is one task's name, never a flag or a variable of the task runner, and replaces the
# golangci-lint step, so that step's own settings do not go with it.
if [ -n "${LINT_TASK:-}" ]; then
  [[ $LINT_TASK =~ ^[A-Za-z0-9_][A-Za-z0-9_:./-]*$ ]] || refuse "lint-task is not a task's name"
  [ -z "${LINT_MODULES:-}${LINT_GOOS:-}" ] ||
    refuse "lint-modules and lint-goos are the golangci-lint step's, which lint-task replaces"
fi

# extra-checks: the repository's own tasks, each its own job. A name is one task's, never a flag or a
# variable of the task runner; a system an entry names is one of checks-os; a timeout is the job's minutes, at most 10.
# paths are the globs of an entry a pull request runs only when it changes one of them: they go to the
# changes action as the whole-tree check "extra-check:<task>" (the extra-paths output).
if [ -n "${EXTRA_CHECKS:-}" ]; then
  extra=$(extra_checks "$EXTRA_CHECKS") ||
    refuse 'extra-checks is not a JSON list of task names and {"task": name, "timeout": minutes, "systems": [runner]} objects'
  jq -e 'all(.[]; .task | test("\\A[A-Za-z0-9_][A-Za-z0-9_:./-]*\\z"))' <<<"$extra" >/dev/null ||
    refuse "extra-checks holds an entry that is not a task's name"
  jq -e --argjson os "${CHECKS_OS:-[\"ubuntu-latest\"]}" '[.[] | objects | .systems // [] | .[]] - $os == []' \
    <<<"$EXTRA_CHECKS" >/dev/null || refuse "extra-checks names a system that checks-os does not list"
  jq -e '(map([.task, .runner]) | unique | length) == length' <<<"$extra" >/dev/null ||
    refuse "extra-checks names a task twice on one system"
  jq -e '[.[] | objects | select(has("timeout")) | .timeout
    | select((type == "number" and . == floor and . >= 1 and . <= 10) | not)] == []' <<<"$EXTRA_CHECKS" >/dev/null ||
    refuse "extra-checks holds a timeout that is not a whole number of minutes from 1 to 10"
  jq -e '[.[] | objects | select(has("paths")) | .paths
    | select((type == "array" and length > 0 and all(.[]; type == "string" and test("\\A[^\\s[:cntrl:]]+\\z"))) | not)] == []' \
    <<<"$EXTRA_CHECKS" >/dev/null || refuse "extra-checks holds paths that are not a list of globs without spaces"
  jq -e 'group_by(.task) | all(.[]; (map(.paths | sort) | unique | length) == 1)' <<<"$extra" >/dev/null ||
    refuse "extra-checks names one task with two different paths"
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

# leg-script: runner -> a script in the repository, run in that runner's first os leg. Only a runner
# with a gating leg: not the Linux runner (the unit job is not a leg) nor an Intel macOS one (report-only).
# And only a runner some run of this call can give an os leg, as the changes action builds os: os-pr,
# os-label (a ci:os pull request), and macos-latest unless macos is never. A key no run reaches (a typo,
# macos-latest beside macos: never with no os-label runner of that name) would never run its script.
if [ -n "${LEG_SCRIPT:-}" ]; then
  pairs=$(jq -r 'if type == "object" and all(.[]; type == "string") then to_entries[] | "\(.key)\t\(.value)" else error end' \
    <<<"$LEG_SCRIPT" 2>/dev/null) || refuse "leg-script is not a JSON object of runner to script"
  leg_runners=$(
    json_lines "${OS_PR:-[\"ubuntu-latest\", \"windows-latest\"]}"
    json_lines "${OS_LABEL:-[\"macos-latest\", \"windows-latest\"]}"
    [ "${MACOS:-always}" = never ] || echo macos-latest
  )
  while IFS=$'\t' read -r r script; do
    [ -n "$r" ] || continue
    script=${script%$'\r'}
    [[ $r =~ ^[A-Za-z0-9._-]+$ ]] || refuse "leg-script names $r, which is not a runner label"
    if [ "$r" = ubuntu-latest ] || is_intel_macos "$r"; then
      refuse "leg-script names $r, which has no os leg that gate reads"
    fi
    grep -qxF -- "$r" <<<"$leg_runners" || refuse "leg-script names $r, which no os leg of this call runs on"
    case $script in '' | /* | ../* | */../* | *\\*) refuse "leg-script script $script is not a path inside the repository" ;; esac
    predates "$script"
    [ -f "$script" ] || refuse "leg-script script $script does not exist"
  done <<<"$pairs"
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
echo "go-lib: settings checked"
