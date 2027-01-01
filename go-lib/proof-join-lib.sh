# shellcheck shell=bash
# proof-join's shared helpers, sourced by go-lib/proof-join-*.sh. Its page: docs/proof-join.md.
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "proof-join: ${JOB:+$JOB: }$*"; }
say() { echo "proof-join: ${JOB:+$JOB: }$*"; }

# hex40 says whether $1 is a full commit sha or tree, in lower case, and nothing else.
hex40() { [[ $1 =~ ^[0-9a-f]{40}$ ]]; }

# get sets body to GitHub's answer for the API path $1, or is red: $2 says what was asked for, and $3 names the
# right of the token that reads it. The caller has sourced go-lib/tree-runs.sh.
get() {
  # shellcheck disable=SC2034 # read by the script that calls it
  body=$(ask "$1") || refuse "could not ask GitHub for $2, which takes $3: $(asked)"
}
