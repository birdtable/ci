#!/usr/bin/env bash
# release-scripts: go-release-proof.yml's prepare and cleanup scripts, at the tag's commit: each one named
# is a file there. The plan has refused a path that leaves the repository; only the tag's tree can say a
# file is not in it. Its page: docs/go-release-proof.md.
#
# In (environment): PREPARE and CLEANUP, repository-relative paths, either empty.
# Out: exit 1 with one ::error line on a script the tag's commit does not hold.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

for s in prepare:PREPARE cleanup:CLEANUP; do
  var=${s#*:}
  p=${!var:-}
  [ -n "$p" ] || continue
  [ -f "$p" ] || red "go-release-proof: refused: ${s%%:*} script $p does not exist"
done
exit 0
