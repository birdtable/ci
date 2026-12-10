#!/usr/bin/env bash
# tools/callers/generate.mjs's cases, run by tests/cases.sh: each green on the repository as it is, red
# under its planted break. bash tests/run.sh callers [case]. A case writes a repository from repo/
# (its workflows under repo/workflows, which the case puts at .github/workflows, so no scanner of this
# repository reads them as its own) and judges what the generator writes there; want/ is what it
# writes from repo/ as it is. YQ names yq where it is not on PATH.
exec bash "$(dirname "${BASH_SOURCE[0]}")/../cases.sh" "$(dirname "${BASH_SOURCE[0]}")" "$@"
