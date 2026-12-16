#!/usr/bin/env bash
# This suite's cases, run by tests/cases.sh: each green on the repository as it is, red under its
# planted break. bash tests/run.sh ref-against-base [case]. canary/check.sh is canary.yml's, not a case.
exec bash "$(dirname "${BASH_SOURCE[0]}")/../cases.sh" "$(dirname "${BASH_SOURCE[0]}")" "$@"
