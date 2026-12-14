#!/usr/bin/env bash
# setup-node-npm's version: which Node to set up, from node-version or node-version-file, read before
# actions/setup-node runs. Exactly one is set. node-version is a release, 24, 24.11 or 24.11.1, as go-release's
# node-version takes it (a file's may start with v): never a range, an alias (lts/*, latest) or a word, so the version a run gets is the one its
# caller names. node-version-file is a regular file git tracks at the commit under test (a link or a
# folder is refused) whose first word is such a release, as an .nvmrc or .node-version holds it.
# Its page: docs/setup-node-npm.md.
#
# In (environment): NODE_VERSION, NODE_VERSION_FILE, run from the repository's root.
# Out: $GITHUB_OUTPUT version (the release, without v). Red on a value it refuses.
set -euo pipefail

red() {
  echo "::error title=setup-node-npm::$*"
  exit 1
}
release='^v?[0-9]+(\.[0-9]+){0,2}$'

v=${NODE_VERSION:-} f=${NODE_VERSION_FILE:-}
[ -n "$v$f" ] || red "neither node-version nor node-version-file is set"
[ -z "$v" ] || [ -z "$f" ] || red "node-version and node-version-file are both set: set one"
if [ -n "$v" ]; then
  [[ $v =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || red "node-version is '$v', which is not a release such as 24 or 24.11.1"
  echo "setup-node-npm: Node $v, from node-version"
else
  case $f in /* | ../* | */../* | *\\* | .. | */..) red "node-version-file, $f, is not a path inside the repository" ;; esac
  mode=$(git ls-files -s -- ":(literal)$f" | awk -v p="$f" '$4 == p { print $1; exit }')
  case $mode in 100644 | 100755) ;; *) red "node-version-file, $f, is not a regular file git tracks in the repository" ;; esac
  { [ -f "$f" ] && [ ! -L "$f" ]; } || red "node-version-file, $f, is not a regular file in the checkout"
  v=$(awk 'NF { print $1; exit }' "$f" | tr -d '\r')
  [[ $v =~ $release ]] || red "node-version-file, $f, holds no release such as 24 or 24.11.1 on its first line"
  echo "setup-node-npm: Node $v, from $f"
fi
echo "version=${v#v}" >>"${GITHUB_OUTPUT:-/dev/stdout}"
