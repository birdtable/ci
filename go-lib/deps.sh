#!/usr/bin/env bash
# deps: each module's checksums (go mod verify), its tidiness (go mod tidy -diff: a go.mod or go.sum
# that tidy would change) and its known vulnerabilities (govulncheck). Licences are not checked yet.
# Its page: docs/go-lib.md, "Jobs" and "Failure messages".
#
# In (environment): MODULES (JSON list), VULN_GOOS (JSON list of the GOOS values govulncheck reads;
# empty: the runner's own). Run from the caller's checkout.
# Out: one red line per module and check that fails, each starting "deps:", and exit 1 on any; and to
# $GITHUB_OUTPUT vuln (success when govulncheck found nothing in any module, else failure) and vuln-sha
# (the commit it read), which go-nightly.yml passes on as its own outputs (SPEC §8).
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

vuln=$(tool govulncheck golang.org/x/vuln/cmd/govulncheck@v1.9.0)
# The systems govulncheck reads: each GOOS vuln-goos lists, since it reads the files GOOS selects, as
# go build does, and an advisory can reach one system alone; empty, the runner's own. A GOOS but
# linux is read with cgo off, as build-matrix builds it. GOOS set for govulncheck would also be the
# system go builds a go-run tool for, which then could not start here, so with a GOOS set the tool is
# built first, for this system, and run by its path, as static.sh does for golangci-lint.
goos_list=('')
if [ -n "${VULN_GOOS:-}" ]; then
  goos_list=()
  while IFS= read -r g; do goos_list+=("$g"); done < <(json_lines "$VULN_GOOS")
  # shellcheck disable=SC2086 # vuln and its tail are a command and its arguments, split on purpose
  case $vuln in
  "go tool "*)
    if ! $vuln -version >/dev/null || ! built=$(go tool -n ${vuln#go tool }) || ! [ -x "$built" ]; then
      bad "deps: govulncheck: $vuln could not be built for this system: the error is above"
      built=false
    fi
    vuln=$built
    ;;
  "go run "*)
    if ! GOBIN="${RUNNER_TEMP:?}/go-lib-vuln" go install ${vuln#go run }; then
      bad "deps: govulncheck: ${vuln#go run } could not be installed: the error is above"
    fi
    vuln=$RUNNER_TEMP/go-lib-vuln/govulncheck
    ;;
  esac
fi
scan=success
while IFS= read -r m; do
  echo "deps: module $m"
  if [ "${VULN_ONLY:-false}" != true ]; then
    (cd "$m" && go mod verify) || bad "deps: go mod verify: module $m: a module's files differ from its checksum"
    (cd "$m" && go mod tidy -diff) || bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"
  fi
  for g in "${goos_list[@]}"; do
    env=()
    on=
    if [ -n "$g" ]; then
      env=("GOOS=$g")
      [ "$g" = linux ] || env+=(CGO_ENABLED=0)
      on=" GOOS=$g:"
      echo "deps: govulncheck, module $m, GOOS=$g"
    fi
    # shellcheck disable=SC2086 # vuln is a command and its arguments
    (cd "$m" && env ${env[@]+"${env[@]}"} $vuln ./...) || {
      scan=failure
      bad "deps: govulncheck: module $m:$on the findings are above"
    }
  done
done < <(json_lines "${MODULES:-[\".\"]}")
out vuln "$scan"
out vuln-sha "$(git rev-parse HEAD 2>/dev/null || true)"
echo "deps: vuln=$scan"
echo "deps: licences: not checked yet"
exit "$failed"
