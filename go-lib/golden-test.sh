#!/usr/bin/env bash
# golden-test: the one command go-golden-update.yml runs the caller's tests with. Its page:
# docs/go-golden-update.md. No gate passes -update; this does, for one package and one pattern, by hand.
#
# In (environment): PKG (already refused by golden-inputs.sh), PATTERN. Out: go test's own status.
set -uo pipefail

exec go test -count=1 -run "$PATTERN" "$PKG" -update
