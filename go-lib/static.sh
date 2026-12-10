#!/usr/bin/env bash
# static: gofmt, go vet and golangci-lint over one domain's packages. On a pull request, gofmt reads
# the changed Go files and golangci-lint reports only findings new since the base (lint-scope:
# changed); on a whole-tree run, or when the lint settings changed, every file and every finding. Its
# page: docs/go-lib.md, "Jobs" and "Failure messages".
#
# In (environment): DOMAIN, CI_PKGS (pkgs.sh's answer for the domain), MODULES (JSON list), BASE (the
# commit the change was read against; empty on a whole-tree run), WHOLE (true when changes answered
# everything or checks.lint is true), LINT_SCOPE, LINT_MODULES (JSON list of the modules golangci-lint
# reads; empty: every module), LINT_NEW_FROM_REV (a full sha: where golangci-lint would report every
# finding, only those newer than it; empty: every line), LINT_GOOS (JSON list of the GOOS values a
# Linux job lints for; empty: the runner's own), LINT_TASK (a task of the repository that lints in place
# of golangci-lint here, run once, with CI_PKGS and CI_LINT_NEW_FROM_REV; empty: golangci-lint),
# LINT_SUMMARY (true: golangci-lint also runs over the whole tree on each system, report-only, and the job summary
# counts its findings by linter, a finding on several systems once), RUNNER_OS. Run from the caller's checkout.
# Out: one red line per finding, each starting "static:", and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${DOMAIN:=all}"
base=${BASE:-}
whole=${WHOLE:-false}
if ! [[ $base =~ ^[0-9a-f]{40}$ ]] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  base=''
  whole=true
fi

# in_pkgs says whether a repository-relative file is in one of CI_PKGS (every file when it is empty).
in_pkgs() {
  local d p
  [ -n "${CI_PKGS:-}" ] || return 0
  d=$(dirname "$1")
  for p in $CI_PKGS; do
    p=${p#./}
    [ -n "$p" ] || p=.
    [ "$p" = "$d" ] && return 0
  done
  return 1
}

# gofmt. A Windows checkout may turn line ends to CRLF, which gofmt would list, so the Linux job of
# the domain reads the files.
if [ "${RUNNER_OS:-Linux}" = Windows ]; then
  echo "static: gofmt: left to the Linux job of $DOMAIN"
else
  if $whole; then
    files=$(git ls-files -- '*.go')
  else
    files=$(git diff --name-only --diff-filter=ACMR "$base" HEAD -- '*.go')
  fi
  list=()
  while IFS= read -r f; do
    case /$f in */testdata/* | */vendor/*) continue ;; esac
    [ -n "$f" ] && [ -f "$f" ] && in_pkgs "$f" && list+=("$f")
  done <<<"$files"
  echo "static: gofmt: ${#list[@]} file(s) of $DOMAIN"
  if [ "${#list[@]}" -gt 0 ]; then
    unformatted=$(gofmt -l "${list[@]}") || bad "static: gofmt could not read a file: the error is above"
    while IFS= read -r f; do
      f=${f%$'\r'}
      [ -n "$f" ] && bad "static: gofmt: $f"
    done <<<"$unformatted"
  fi
fi

lint=$(tool golangci-lint github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.15.0)
new=()
if [ "${LINT_SCOPE:-changed}" = changed ] && ! $whole; then
  new=(--new-from-rev="$base")
elif [ -n "${LINT_NEW_FROM_REV:-}" ]; then
  git cat-file -e "$LINT_NEW_FROM_REV^{commit}" 2>/dev/null ||
    bad "static: lint-new-from-rev: this checkout holds no commit $LINT_NEW_FROM_REV"
  new=(--new-from-rev="$LINT_NEW_FROM_REV")
fi

# The systems golangci-lint reads: on a Linux job, each GOOS lint-goos lists, so a file built for one
# system only is linted; anywhere else, or with lint-goos empty, the runner's own. A GOOS but linux is
# read with cgo off, as build-matrix builds it, since a cross cgo build has no C toolchain here.
goos_list=('')
if [ -n "${LINT_GOOS:-}" ]; then
  if [ "${RUNNER_OS:-Linux}" = Linux ]; then
    goos_list=()
    while IFS= read -r g; do goos_list+=("$g"); done < <(json_lines "$LINT_GOOS")
  else
    echo "static: lint-goos is read by the Linux job of $DOMAIN: this job lints its own system"
  fi
fi
# GOOS set for golangci-lint would also be the system go builds a go-run tool for, which then could
# not start here. So when a GOOS is set, a tool run through go is built first, for this system, and
# run by its path: go tool's from the build cache (go tool -n names it), go run's by go install.
if [ -n "${goos_list[*]}" ]; then
  # shellcheck disable=SC2086 # lint and its tail are a command and its arguments, split on purpose
  case $lint in
  "go tool "*)
    if ! $lint version >/dev/null || ! built=$(go tool -n ${lint#go tool }) || ! [ -x "$built" ]; then
      red "static: golangci-lint: $lint could not be built for this system: the error is above"
    fi
    lint=$built
    ;;
  "go run "*)
    if ! GOBIN="${RUNNER_TEMP:?}/go-lib-lint" go install ${lint#go run }; then
      red "static: golangci-lint: ${lint#go run } could not be installed: the error is above"
    fi
    lint=$RUNNER_TEMP/go-lib-lint/golangci-lint
    ;;
  esac
fi
# lint_run runs golangci-lint in module $1 for GOOS $2 (empty: the runner's own) over pkgs.
lint_run() {
  local m=$1 g=$2 env=()
  if [ -n "$g" ]; then
    env=(GOOS="$g")
    [ "$g" = linux ] || env+=(CGO_ENABLED=0)
  fi
  echo "static: module $m: ${env[*]-}${env[*]+ }$lint run ${new[*]-} $pkgs"
  # shellcheck disable=SC2086 # lint is a command and its arguments; pkgs a list of ./paths
  (cd "$m" && env ${env[@]+"${env[@]}"} $lint run ${new[@]+"${new[@]}"} $pkgs) ||
    bad "static: golangci-lint: module $m${g:+: GOOS=$g}: the findings are above"
}
while IFS= read -r m; do
  pkgs=$(module_pkgs "$m")
  [ -n "$pkgs" ] || continue
  echo "static: module $m: go vet $pkgs"
  # shellcheck disable=SC2086 # pkgs is a list of ./paths, none with a space
  (cd "$m" && go vet $pkgs) || bad "static: go vet: module $m: the findings are above"
  [ -z "${LINT_TASK:-}" ] || continue
  if [ -n "${LINT_MODULES:-}" ] && ! grep -qxF -- "$m" < <(json_lines "$LINT_MODULES"); then
    echo "static: module $m: golangci-lint left out, as lint-modules does not list it"
    continue
  fi
  for g in "${goos_list[@]}"; do
    lint_run "$m" "$g"
  done
done < <(json_lines "${MODULES:-[\".\"]}")
# The findings by linter, when the caller asked for them (lint-summary): golangci-lint over the whole of each linted
# module, for each system of goos_list, with no new-from-rev, as a run of its own that gates nothing, so a library sees
# every finding it carries and a red lint is still the gating runs above. One table in the job summary, a finding that
# several systems report counted once. A run that ends with more than the findings' exit (1) did not lint, and is red.
if [ "${LINT_SUMMARY:-false}" = true ] && [ -z "${LINT_TASK:-}" ]; then
  lint_json=${RUNNER_TEMP:-${TMPDIR:-/tmp}}/go-lib-lint-json
  mkdir -p "$lint_json"
  lint_runs=0
  while IFS= read -r m; do
    [ -n "$(module_pkgs "$m")" ] || continue
    # lint-modules narrows the count as it narrows the gating lint
    if [ -n "${LINT_MODULES:-}" ]; then
      grep -qxF -- "$m" < <(json_lines "$LINT_MODULES") || continue
    fi
    for g in "${goos_list[@]}"; do
      env=()
      if [ -n "$g" ]; then
        env=(GOOS="$g")
        [ "$g" = linux ] || env+=(CGO_ENABLED=0)
      fi
      echo "static: module $m: findings by linter: ${env[*]-}${env[*]+ }$lint run ./..."
      status=0
      lint_runs=$((lint_runs + 1))
      # shellcheck disable=SC2086 # lint is a command and its arguments
      (cd "$m" && env ${env[@]+"${env[@]}"} $lint run --allow-parallel-runners --timeout 20m \
        --output.json.path="$lint_json/lint-$lint_runs.json" --output.text.path=/dev/null ./...) || status=$?
      if [ "$status" -gt 1 ]; then bad "static: golangci-lint: module $m${g:+: GOOS=$g}: the count's run ended with exit $status"; fi
    done
  done < <(json_lines "${MODULES:-[\".\"]}")
  if compgen -G "$lint_json/lint-*.json" >/dev/null; then
    key='[.FromLinter, .Pos.Filename, .Pos.Line, .Pos.Column, .Text]'
    {
      echo "### golangci-lint, by linter (the whole tree; a finding on several systems counts once)"
      echo ""
      echo "| linter | findings |"
      echo "| --- | --- |"
      jq -s -r "[.[].Issues[]?] | unique_by($key) | group_by(.FromLinter) | map({l: .[0].FromLinter, n: length})
        | sort_by(-.n, .l)[] | \"| \\(.l) | \\(.n) |\"" "$lint_json"/lint-*.json
      echo "| all | $(jq -s "[.[].Issues[]?] | unique_by($key) | length" "$lint_json"/lint-*.json) |"
    } | { while IFS= read -r l; do summary "$l"; done; }
  fi
fi
# lint-task: the repository's own task lints, as one that builds its own golangci-lint does. It is told
# the commit golangci-lint would have reported from here; empty means every finding.
if [ -n "${LINT_TASK:-}" ]; then
  runner=$(tool task '') ||
    red "static: lint-task $LINT_TASK: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod"
  from=${new[*]-}
  from=${from#--new-from-rev=}
  echo "static: $DOMAIN: $runner $LINT_TASK (CI_LINT_NEW_FROM_REV=$from)"
  # shellcheck disable=SC2086 # runner is a command and its arguments
  CI_LINT_NEW_FROM_REV=$from $runner "$LINT_TASK" ||
    bad "static: lint-task $LINT_TASK: the findings are above"
fi
exit "$failed"
