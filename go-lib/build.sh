#!/usr/bin/env bash
# build-matrix: go vet and go build of the reached packages of each module for one GOOS/GOARCH,
# cross-compiled on Linux with cgo off. Its page: docs/go-lib.md, "Jobs".
#
# In (environment): TARGET (GOOS/GOARCH), CI_PKGS (empty for the whole of each module), MODULES
# (JSON list). Run from the caller's checkout.
# Out: one red line per module and step that fails, each starting "build-matrix:", and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[[ ${TARGET:-} =~ ^[a-z0-9]+/[a-z0-9]+$ ]] || red "build-matrix: target '${TARGET:-}' is not GOOS/GOARCH"
export GOOS=${TARGET%/*} GOARCH=${TARGET#*/} CGO_ENABLED=0 CI_TARGET=$TARGET
while IFS= read -r m; do
  pkgs=$(module_pkgs "$m")
  [ -n "$pkgs" ] || continue
  echo "build-matrix: $TARGET: module $m: $pkgs"
  # shellcheck disable=SC2086 # pkgs is a list of ./paths, none with a space
  (cd "$m" && go vet $pkgs) || bad "build-matrix: $TARGET: go vet: module $m: the findings are above"
  # shellcheck disable=SC2086
  (cd "$m" && go build $pkgs) || bad "build-matrix: $TARGET: go build: module $m: the errors are above"
done < <(json_lines "${MODULES:-[\".\"]}")
exit "$failed"
