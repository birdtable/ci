#!/usr/bin/env bash
# ref-against-base's inputs, read before any code of the caller is checked out. Its page:
# docs/ref-against-base.md.
#
# Each input is checked as text, then the ref and the base are each resolved to one commit of the
# caller's repository, so both sides run at a commit named when the run began, and the outputs name it.
# In (environment): COMMAND, MARKER, END, REF, BASE, TITLE, NAME, FIXTURES_KEY, FIXTURES_HASH,
# GO_VERSION_FILE, REPO (owner/name), and GH_TOKEN for gh api. RESOLVE=false checks the text alone
# (the tests). Out: ref-sha and base-sha in GITHUB_OUTPUT, or one ::error line and exit 1.
set -euo pipefail

red() {
  echo "::error title=ref-against-base::$*"
  exit 1
}

[ -n "${COMMAND//[[:space:]]/}" ] || red "command is empty: name the test to run at each ref"
[ -n "$MARKER" ] || red "marker is empty: the table is the log lines after the line it matches"

# The marker and the end are grep -E patterns. grep exits 2 on one it cannot compile.
ere() {
  local status=0
  grep -E -e "$2" </dev/null >/dev/null 2>&1 || status=$?
  [ "$status" -le 1 ] || red "$1 is not an extended regular expression grep -E takes"
}
ere marker "$MARKER"
[ -z "$END" ] || ere end "$END"

# A ref is a branch, a tag or a commit, as GitHub names one in a URL: no .., no leading - or /, and
# none of the characters git refuses in a ref, a backtick and a quote among them.
refname() {
  [[ $2 =~ ^[A-Za-z0-9._][A-Za-z0-9._/-]{0,199}$ ]] && [[ $2 != *..* ]] && [[ $2 != */ ]] && [[ $2 != *//* ]] ||
    red "$1 '${2//[^A-Za-z0-9._\/-]/?}' is not a branch, a tag or a commit"
}
refname ref "$REF"
refname base "$BASE"

[[ $NAME =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || red "name is not 1 to 64 of [A-Za-z0-9._-], starting with a letter or digit"
[[ $TITLE =~ ^[^[:cntrl:]]{1,200}$ ]] || red "title is not one line of 1 to 200 characters"
[ -z "$FIXTURES_KEY" ] || [[ $FIXTURES_KEY =~ ^[A-Za-z0-9._-]{1,200}$ ]] ||
  red "fixtures-key is not 1 to 200 of [A-Za-z0-9._-]"
[ -z "$FIXTURES_HASH" ] || [ -n "$FIXTURES_KEY" ] || red "fixtures-hash is set and fixtures-key is not: the hash is part of the key"
[ -z "$FIXTURES_HASH" ] || [[ $FIXTURES_HASH =~ ^[^[:cntrl:]]{1,200}$ ]] || red "fixtures-hash is not one glob pattern on one line"
if [ -n "$GO_VERSION_FILE" ]; then
  [[ $GO_VERSION_FILE =~ ^[A-Za-z0-9._][A-Za-z0-9._/-]{0,199}$ ]] && [[ /$GO_VERSION_FILE/ != */../* ]] ||
    red "go-version-file is not a path inside the repository"
fi

[ "${RESOLVE:-true}" = true ] || exit 0

[[ $REPO =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || red "no repository to read"
# One commit for each, or nothing runs.
resolve() {
  local sha
  sha=$(gh api "repos/$REPO/commits/$2" --jq .sha 2>/dev/null) || red "$1 '$2' names no commit of $REPO"
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || red "$1 '$2' names no single commit of $REPO"
  echo "$1-sha=$sha" >>"$GITHUB_OUTPUT"
  echo "$1: $2 at $sha"
}
resolve ref "$REF"
resolve base "$BASE"
