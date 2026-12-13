#!/usr/bin/env bash
# This suite's cases, run by tests/cases.sh: each green on the repository as it is, red under its
# planted break. bash tests/run.sh <suite> [case].
exec bash "$(dirname "${BASH_SOURCE[0]}")/../cases.sh" "$(dirname "${BASH_SOURCE[0]}")" "$@"
