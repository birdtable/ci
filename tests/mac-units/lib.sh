#!/usr/bin/env bash
# tools/mac-units's cases and its table against the workflows, run by tests/cases.sh: each green on the
# repository as it is, red under its planted break. bash tests/run.sh mac-units [case]. Needs git, jq,
# node and yq; YQ names yq where it is not on PATH.
exec bash "$(dirname "${BASH_SOURCE[0]}")/../cases.sh" "$(dirname "${BASH_SOURCE[0]}")" "$@"
