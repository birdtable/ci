#!/usr/bin/env bash
# deps: each module's tidiness (go mod tidy -diff: a go.mod or go.sum that tidy would change), its
# checksums (go mod download, then go mod verify) and its known vulnerabilities (govulncheck). Licences
# are not checked yet. The go.mod and go.sum judged are the commit's, whatever a step before this one, the
# caller's prepare above all, made of them.
# Its page: docs/go-lib.md, "Jobs" and "Failure messages".
#
# In (environment): MODULES (JSON list), VULN_GOOS (JSON list of the GOOS values govulncheck reads;
# empty: the runner's own). Run from the caller's checkout.
#
# go-nightly with cgo: true and vuln-goos scans each system on its own runner, since cgo needs that
# system's C toolchain (docs/go-nightly.md, "A module that needs cgo"):
#   a leg      VULN_LEG, the one system it scans, with VULN_ONLY=true: red unless the runner is that
#              system, and scanned with cgo on.
#   deps       VULN_CGO=true and no VULN_LEG: it tidies and verifies, scans nothing itself, and its
#              vuln is success only when every leg job ended success. LEG_RESULT is deps-leg's result
#              (linux and windows) and MACOS_LEG_RESULT deps-leg-macos's (darwin).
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
scan=success
join=false
[ "${VULN_CGO:-false}" != true ] || [ -z "${VULN_GOOS:-}" ] || [ -n "${VULN_LEG:-}" ] || join=true
if [ -n "${VULN_LEG:-}" ]; then
  host=$(go env GOHOSTOS | tr -d '\r')
  if [ "$host" != "$VULN_LEG" ]; then
    out vuln failure
    red "deps: govulncheck: the leg for $VULN_LEG runs on a '$host' runner, so nothing was scanned"
  fi
fi
if [ "$join" = true ]; then
  goos_list=()
elif [ -n "${VULN_GOOS:-}" ]; then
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
# as_committed puts module $1's go.mod and go.sum back as HEAD holds them, and says so where one had changed: a
# prepare that downloads repairs them, and tidy would then pass over a fault the commit holds. A go.sum the
# commit lacks is taken away, since its absence is such a fault. A module whose go.mod the commit does not hold
# is written by prepare, so there is nothing to put back.
as_committed() {
  local f p
  if ! git rev-parse -q --verify 'HEAD^{commit}' >/dev/null 2>&1; then
    bad "deps: module $1: the commit could not be read, so its go.mod and go.sum are not judged"
    return
  fi
  if ! git cat-file -e "HEAD:./$1/go.mod" 2>/dev/null; then
    echo "deps: module $1: the commit holds no go.mod for it, so its files are judged as they are here"
    return
  fi
  for f in go.mod go.sum; do
    p=$1/$f
    if git cat-file -e "HEAD:./$p" 2>/dev/null; then
      ! git diff --quiet --no-ext-diff HEAD -- "$p" || continue
      git -c core.hooksPath=/dev/null checkout -q HEAD -- "$p" || {
        bad "deps: module $1: $f could not be put back as the commit holds it, so it is not judged: the error is above"
        continue
      }
    elif [ -e "$p" ]; then
      rm -f "$p"
    else
      continue
    fi
    echo "deps: module $1: a step before this check, such as prepare, had changed $f: it is put back as the commit holds it, and judged so"
  done
}
while IFS= read -r m; do
  echo "deps: module $m"
  if [ "${VULN_ONLY:-false}" != true ]; then
    as_committed "$m"
    # tidy first: go mod download repairs go.mod and go.sum in place, and tidy would then pass over a
    # fault the commit holds. verify last: it passes over a module that is not in the cache, so on a
    # cold cache with no download before it, it is green having checked nothing.
    # GOWORK=off: go mod tidy reads no go.work, and in a workspace the download would fetch the whole
    # module graph. Off, it fetches the modules go.mod requires, which a green tidy has fetched already.
    (cd "$m" && go mod tidy -diff) || bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"
    if (cd "$m" && GOWORK=off go mod download); then
      (cd "$m" && GOWORK=off go mod verify) ||
        bad "deps: go mod verify: module $m: a module's files differ from its checksum"
    else
      bad "deps: go mod download: module $m: a module could not be fetched, so none was verified: the error is above"
    fi
  fi
  for g in ${goos_list[@]+"${goos_list[@]}"}; do
    env=()
    on=
    if [ -n "$g" ]; then
      env=("GOOS=$g")
      if [ -n "${VULN_LEG:-}" ]; then
        env+=(CGO_ENABLED=1)
      elif [ "$g" != linux ]; then
        env+=(CGO_ENABLED=0)
      fi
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
# judge: $1 a leg job, $2 the systems it scans, $3 its result. Only success counts: a leg that failed,
# was cancelled or skipped, or gave no result scanned nothing that can be vouched for.
unvouched() { scan=failure; bad "deps: govulncheck: $*"; }
judge() {
  if [ "$3" = success ]; then
    echo "deps: govulncheck: the leg job $1 ($2): success"
  else
    unvouched "the leg job $1 ($2) ended ${3:-with no result}, not success"
  fi
}
if [ "$join" = true ]; then
  systems=$(json_lines "$VULN_GOOS") || systems=
  [ -n "$systems" ] || unvouched "vuln-goos names no system, so no leg scanned any"
  others=$(grep -vx -e darwin -e '' <<<"$systems" | tr '\n' ' ')
  [ -z "$others" ] || judge deps-leg "${others% }" "${LEG_RESULT:-}"
  ! grep -qx darwin <<<"$systems" || judge deps-leg-macos darwin "${MACOS_LEG_RESULT:-}"
fi
out vuln "$scan"
out vuln-sha "$(git rev-parse HEAD 2>/dev/null || true)"
echo "deps: vuln=$scan"
echo "deps: licences: not checked yet"
exit "$failed"
