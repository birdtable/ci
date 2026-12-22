#!/usr/bin/env bash
# The canary's extra-check that names an artifact (canary.yml, content-workflow): it makes the folder its
# entry names, with a hidden file and a link that stays inside, and canary-artifact-check.sh reads what was
# uploaded. canary-no-artifact.sh runs it under an entry without the field.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"
mkdir -p out/canary-artifact/sub
echo "made at $(git rev-parse HEAD)" >out/canary-artifact/sub/made
echo hidden >out/canary-artifact/.hidden
ln -s sub/made out/canary-artifact/link
