#!/usr/bin/env bash
# proof-join-script: runs the caller's join-script over the files go-lib/proof-join-parts.sh checked. The script gets
#   PROOF_PARTS   the folder with <artifact>/<file> for each artifact proofs names, and proof-run.json
#   PROOF_RUN     that proof-run.json: the run that proves the commit, and what was read of it
#   PROOF_SOURCE  the commit
#   PROOF_OUT     an empty folder, for the one file it makes
# and no token, an empty stdin, and none of the runner's own files. What it prints decides nothing. The file it leaves
# is checked by content/artifact-fetched.sh, in the step after this one. Its page: docs/proof-join.md.
#
# In (environment): JOIN_SCRIPT (the join-script input), PARTS (the folder of files), RUNNER_TEMP, GITHUB_OUTPUT. Run
# from the root of the caller's checkout.
# Out: out=<the folder PROOF_OUT was> to $GITHUB_OUTPUT, or exit 1.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"
# shellcheck source=content/script-path.sh
. "$here/../content/script-path.sh"

script=${JOIN_SCRIPT:-}
[ -n "$script" ] || refuse "the join-script setting is empty: name a file from the repository's root"
why=$(script_path_refusal join-script "$script") || refuse "$why"
run=${PARTS:-}/proof-run.json
source=$(jq -r '.source' "$run" 2>/dev/null)
hex40 "$source" || refuse "proof-run.json names no commit"
dir=$(mktemp -d "${RUNNER_TEMP:?}/proof-join-out.XXXXXX") || refuse "could not make a folder for the joined file"
say "running $script"
env -u GITHUB_OUTPUT -u GITHUB_ENV -u GITHUB_PATH -u GITHUB_STATE -u GITHUB_STEP_SUMMARY \
  PROOF_PARTS="$PARTS" PROOF_RUN="$run" PROOF_SOURCE="$source" PROOF_OUT="$dir" \
  bash "./$script" </dev/null || refuse "$script failed"
say "$script ended green; what it left in \$PROOF_OUT is checked next"
echo "out=$dir" >>"${GITHUB_OUTPUT:?}"
