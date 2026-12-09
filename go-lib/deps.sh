#!/usr/bin/env bash
# deps: each module's checksums (go mod verify), its tidiness (go mod tidy -diff: a go.mod or go.sum
# that tidy would change) and its known vulnerabilities (govulncheck). Licences are not checked yet.
# Its page: docs/go-lib.md, "Jobs" and "Failure messages".
#
# In (environment): MODULES (JSON list). Run from the caller's checkout.
# Out: one red line per module and check that fails, each starting "deps:", and exit 1 on any; and to
# $GITHUB_OUTPUT vuln (success when govulncheck found nothing in any module, else failure) and vuln-sha
# (the commit it read), which go-nightly.yml passes on as its own outputs (SPEC §8).
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

vuln=$(tool govulncheck golang.org/x/vuln/cmd/govulncheck@v1.9.0)
scan=success
while IFS= read -r m; do
  echo "deps: module $m"
  (cd "$m" && go mod verify) || bad "deps: go mod verify: module $m: a module's files differ from its checksum"
  (cd "$m" && go mod tidy -diff) || bad "deps: go mod tidy: module $m: tidy would change go.mod or go.sum, as above"
  # shellcheck disable=SC2086 # vuln is a command and its arguments
  (cd "$m" && $vuln ./...) || {
    scan=failure
    bad "deps: govulncheck: module $m: the findings are above"
  }
done < <(json_lines "${MODULES:-[\".\"]}")
out vuln "$scan"
out vuln-sha "$(git rev-parse HEAD 2>/dev/null || true)"
echo "deps: vuln=$scan"
echo "deps: licences: not checked yet"
exit "$failed"
