#!/usr/bin/env bash
# resolve-modules: go-release-proof.yml's module list, read from the checkout of the tag's commit: the
# literal MODULES, or what modules-from.sh reads of MODULES_FROM (a go.work, a file or a glob), or ["."].
# Run in the caller's checkout. release-plan.sh has already refused the two set together.
# In (environment): MODULES (JSON list, may be empty), MODULES_FROM (may be empty).
# Out: modules=<JSON list> to $GITHUB_OUTPUT; exit 1 with the refusal of modules-from.sh.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -n "${MODULES_FROM:-}" ]; then
  if ! MODULES=$(MODULES_FROM=$MODULES_FROM bash "$(dirname "${BASH_SOURCE[0]}")/modules-from.sh"); then
    echo "$MODULES"
    exit 1
  fi
fi
MODULES=${MODULES:-[\".\"]}
out modules "$(jq -c . <<<"$MODULES")"
