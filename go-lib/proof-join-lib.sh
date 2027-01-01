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

# The bytes read of one artifact's archive, by the size GitHub gives and again while it is downloaded.
# shellcheck disable=SC2034 # read by the scripts that source this file
max_archive=10485760

# chosen prints the fields $1 (jq) of each artifact go-lib/proof-join-run.sh chose, a line an artifact, and fails when
# there is none. The names and ids were held to plain characters before they were written there.
chosen() { jq -r -e ".artifacts[] | [$1] | @tsv" "${STATE:-}/proof-run.json" 2>/dev/null; }

# sha256_of prints the sha256 of file $1.
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -c1-64
}
