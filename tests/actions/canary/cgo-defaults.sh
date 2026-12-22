#!/usr/bin/env bash
# canary's engine-darwin job: go-release.yml's own defaults for a cgo row, read from the file and written to
# GITHUB_ENV under the names go-release's engine job gives go-lib/release-cgo.sh. Run from the
# repository's root, with yq (mikefarah's, on the hosted images) on PATH. An input that is not there, or
# has no default, is red: yq prints null for it.
set -euo pipefail

while read -r var input; do
  value=$(INPUT=$input yq '.on.workflow_call.inputs[strenv(INPUT)].default' .github/workflows/go-release.yml)
  case $value in
  null | *$'\n'*)
    echo "::error title=canary::go-release.yml's input $input has no default of one line: '$value'"
    exit 1
    ;;
  esac
  echo "$input: '$value'"
  printf '%s=%s\n' "$var" "$value" >>"$GITHUB_ENV"
done <<'INPUTS'
GOFLAGS_IN cgo-goflags
CFLAGS_IN cgo-cflags
LDFLAGS_IN cgo-ldflags
LDFLAGS_DARWIN cgo-ldflags-darwin
LDFLAGS_WINDOWS cgo-ldflags-windows
EPOCH_IN source-date-epoch
INPUTS
