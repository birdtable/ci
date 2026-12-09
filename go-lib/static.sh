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
# finding, only those newer than it; empty: every line), RUNNER_OS. Run from the caller's checkout.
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
while IFS= read -r m; do
  pkgs=$(module_pkgs "$m")
  [ -n "$pkgs" ] || continue
  echo "static: module $m: go vet $pkgs"
  # shellcheck disable=SC2086 # pkgs is a list of ./paths, none with a space
  (cd "$m" && go vet $pkgs) || bad "static: go vet: module $m: the findings are above"
  if [ -n "${LINT_MODULES:-}" ] && ! grep -qxF -- "$m" < <(json_lines "$LINT_MODULES"); then
    echo "static: module $m: golangci-lint left out, as lint-modules does not list it"
    continue
  fi
  echo "static: module $m: $lint run ${new[*]-} $pkgs"
  # shellcheck disable=SC2086 # lint is a command and its arguments; pkgs a list of ./paths
  (cd "$m" && $lint run ${new[@]+"${new[@]}"} $pkgs) || bad "static: golangci-lint: module $m: the findings are above"
done < <(json_lines "${MODULES:-[\".\"]}")
exit "$failed"
