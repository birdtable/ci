#!/usr/bin/env bash
# content/toolchain.sh: the toolchain files of an extra-check entry (go-version-file, node-version-file),
# read in the job before the setup action that uses them. Each must be a regular file git tracks at the
# commit under test, so a link or a folder is refused, and hold a version: a go.mod's `go` line, a node
# file's first line (a release such as 24.23.0, or v24.23.0). A Go entry sets GOTOOLCHAIN=local for the
# rest of the job: the version the file names is the one that runs, and no other toolchain is fetched.
# Its page: docs/content.md, "extra-checks".
#
# In (environment): GO_FILE, NODE_FILE (the entry's fields, empty for none), run from the repository's
# root. Out: $GITHUB_ENV (GOTOOLCHAIN=local when GO_FILE is set). Red on a file it refuses.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

# tracked_file <setting> <path>: red unless the path is a regular file the index holds.
tracked_file() {
  local mode
  mode=$(git ls-files -s -- ":(literal)$2" | awk -v p="$2" '$4 == p { print $1; exit }')
  case $mode in 100644 | 100755) ;; *) red "content: $1, $2, is not a regular file git tracks in the repository" ;; esac
  { [ -f "$2" ] && [ ! -L "$2" ]; } || red "content: $1, $2, is not a regular file in the checkout"
}

if [ -n "${GO_FILE:-}" ]; then
  tracked_file go-version-file "$GO_FILE"
  awk '$1 == "go" && $2 ~ /^[0-9]+\.[0-9]+(\.[0-9]+)?$/ { found = 1 } END { exit !found }' "$GO_FILE" ||
    red "content: go-version-file, $GO_FILE, has no go line naming a version"
  echo "GOTOOLCHAIN=local" >>"${GITHUB_ENV:-/dev/stdout}"
  echo "content: Go from $GO_FILE, the toolchain local"
fi
if [ -n "${NODE_FILE:-}" ]; then
  tracked_file node-version-file "$NODE_FILE"
  first=$(awk 'NF { print $1; exit }' "$NODE_FILE" | tr -d '\r')
  [[ $first =~ ^v?[0-9]+(\.[0-9]+){0,2}$ ]] ||
    red "content: node-version-file, $NODE_FILE, holds no version on its first line"
  echo "content: Node from $NODE_FILE"
fi
