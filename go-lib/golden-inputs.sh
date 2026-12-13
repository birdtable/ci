#!/usr/bin/env bash
# golden-inputs: go-golden-update.yml's inputs, refused before anything is fetched or run. Its page:
# docs/go-golden-update.md.
#
# In (environment): BRANCH, PACKAGE, PATTERN, PREPARE (empty for none), GO_VERSION_FILE, OWN_MODULE
# (true or false), TIMEOUT_MINUTES. Nothing is read from the repository: it is not checked out yet.
# Out: one line saying what runs; exit 1, naming the input, on one it refuses.
#
# The branch is a plain branch name alone: not one that begins with - or refs/ (a pull request's
# head, a tag), not 7 to 40 hex characters (a commit), not one with a character outside
# [A-Za-z0-9._/-] or a leading or trailing /, and one git takes. The package is a ./ path of the
# caller's module, with no .. and only [A-Za-z0-9_./-], or ./... for every package. The pattern is
# one non-empty line.
set -uo pipefail
export LC_ALL=C
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "golden-update: $1, so nothing runs"; }

# inside_path <setting> <value>: a relative path of the repository, written from its root.
inside_path() {
  [[ $2 =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "$1 holds a character outside [A-Za-z0-9._/-]: name a file from the repository's root"
  case /$2/ in
  //*) refuse "$1 is an absolute path: name a file from the repository's root" ;;
  */../* | */./*) refuse "$1 holds a . or .. part: name a file from the repository's root" ;;
  esac
}

BRANCH=${BRANCH-}
PACKAGE=${PACKAGE-}
PATTERN=${PATTERN-}
case $BRANCH in
-*) refuse "branch begins with -" ;;
esac
case $BRANCH in
refs/*) refuse "branch starts with refs/: give a branch's own name" ;;
esac
if [[ $BRANCH =~ ^[0-9a-fA-F]{7,40}$ ]]; then refuse "branch is 7 to 40 hex characters, a commit's name"; fi
case $BRANCH in
'' | *[!A-Za-z0-9._/-]* | /* | */) refuse "branch is empty or holds a character a plain branch name does not" ;;
esac
git check-ref-format --branch "$BRANCH" >/dev/null 2>&1 || refuse "branch is not a name git takes"

case $PACKAGE in
./*) ;;
*) refuse "package is not a ./ path of this module" ;;
esac
case $PACKAGE in
./...) ;;
*[!A-Za-z0-9_./-]* | *..*) refuse "package holds a character a package path of this module does not" ;;
esac
if [ "${OWN_MODULE-}" = true ] && [ "$PACKAGE" = ./... ]; then
  refuse "own-module is true, and package ./... names no one module"
fi
case ${OWN_MODULE-} in
true | false) ;;
*) refuse "own-module is not true or false" ;;
esac

[ -n "$PATTERN" ] || refuse "pattern is empty"
case $PATTERN in
*$'\n'* | *$'\r'*) refuse "pattern holds a line break" ;;
esac

[ -z "${PREPARE-}" ] || inside_path prepare "$PREPARE"
[ -n "${GO_VERSION_FILE-}" ] || refuse "go-version-file is empty"
inside_path go-version-file "$GO_VERSION_FILE"
[[ ${TIMEOUT_MINUTES-} =~ ^[1-9][0-9]{0,2}$ ]] && [ "$TIMEOUT_MINUTES" -le 360 ] ||
  refuse "timeout-minutes is not a number of minutes from 1 to 360"

echo "golden-update: $PACKAGE, tests matching '$PATTERN', at the head of $BRANCH"
