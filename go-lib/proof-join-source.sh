#!/usr/bin/env bash
# proof-join-source: names the commit whose proof is wanted. With no source-script it is the run's own commit; with
# one, it is what the caller's script writes to the file $PROOF_SOURCE_FILE: 40 small hex digits and a line end, and
# nothing else. What the script prints decides nothing. Its page: docs/proof-join.md.
#
# This job runs the caller's code, so its answer is worth no more than that code: go-lib/proof-join-run.sh, in a job
# that runs none, checks the commit afresh.
#
# In (environment): SOURCE_SCRIPT (the source-script input, may be empty), DEFAULT_SOURCE (github.sha), RUNNER_TEMP,
# GITHUB_OUTPUT. Run from the root of the caller's checkout.
# Out: source=<sha> to $GITHUB_OUTPUT, or exit 1.
set -uo pipefail
# shellcheck source=go-lib/proof-join-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/proof-join-lib.sh"
# shellcheck source=content/script-path.sh
. "$(dirname "${BASH_SOURCE[0]}")/../content/script-path.sh"

script=${SOURCE_SCRIPT:-}
if [ -z "$script" ]; then
  source=${DEFAULT_SOURCE:-}
  hex40 "$source" || refuse "github.sha is not a full 40-hex commit sha"
  say "$source, the run's own commit"
else
  why=$(script_path_refusal source-script "$script") || refuse "$why"
  dir=$(mktemp -d "${RUNNER_TEMP:?}/proof-join-source.XXXXXX") || refuse "could not make a folder for the answer"
  answer=$dir/commit
  say "running $script"
  env -u GITHUB_OUTPUT -u GITHUB_ENV -u GITHUB_PATH -u GITHUB_STATE -u GITHUB_STEP_SUMMARY \
    PROOF_SOURCE_FILE="$answer" bash "./$script" </dev/null || refuse "$script failed"
  if [ ! -f "$answer" ] || [ -L "$answer" ]; then
    refuse "$script wrote no plain file at \$PROOF_SOURCE_FILE"
  fi
  # The whole file is compared, so a second line, a missing line end or a NUL is red too.
  source=$(head -c 40 "$answer" | LC_ALL=C tr -cd '0-9a-f')
  if ! hex40 "$source" || ! printf '%s\n' "$source" | cmp -s - "$answer"; then
    refuse "$script's answer is not 40 small hex digits and a line end, and nothing else"
  fi
  say "$source, by $script"
fi
echo "source=$source" >>"${GITHUB_OUTPUT:?}"
