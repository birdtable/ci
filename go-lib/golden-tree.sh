#!/usr/bin/env bash
# golden-tree: the files of the caller's checkout that go-golden-update.yml reads or runs, refused
# before any of them is. Its page: docs/go-golden-update.md.
#
# Run from the root of the checkout at the branch's head. The go-version-file must be a regular file git
# tracks; a prepare script must be a tracked regular file with mode 100755 (executable), and is not run
# here; with own-module, the package must be a folder of the checkout, no part of it a symbolic link,
# holding a go.mod git tracks, a module of its own.
#
# In (environment): GO_VERSION_FILE, PREPARE (empty for none), OWN_MODULE (true or false), PACKAGE.
# Out: exit 1, naming the setting, on a file it refuses.
set -uo pipefail
export LC_ALL=C
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "golden-update: $1, so nothing runs"; }

# mode_of <path>: the mode of the one index entry the path names, empty for none (a folder lists many).
mode_of() {
  git ls-files -s -- ":(literal)$1" | awk -v p="$1" '$4 == p { print $1; exit }'
}

mode=$(mode_of "$GO_VERSION_FILE")
case $mode in 100644 | 100755) ;; *) refuse "go-version-file, $GO_VERSION_FILE, is not a regular file git tracks in the branch" ;; esac
{ [ -f "$GO_VERSION_FILE" ] && [ ! -L "$GO_VERSION_FILE" ]; } || refuse "go-version-file, $GO_VERSION_FILE, is not a regular file in the checkout"

if [ -n "${PREPARE-}" ]; then
  mode=$(mode_of "$PREPARE")
  [ "$mode" = 100755 ] || refuse "prepare, $PREPARE, is not an executable file (mode 100755) git tracks in the branch"
  { [ -f "$PREPARE" ] && [ ! -L "$PREPARE" ]; } || refuse "prepare, $PREPARE, is not a regular file in the checkout"
fi

if [ "${OWN_MODULE-}" = true ]; then
  dir=${PACKAGE#./}
  dir=${dir%/}
  [ -n "$dir" ] || refuse "own-module is true, and package $PACKAGE is the root, not a module of its own"
  walked=
  rest=$dir
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    if [ "$part" = "$rest" ]; then rest=; else rest=${rest#*/}; fi
    [ -n "$part" ] || continue
    walked=${walked:+$walked/}$part
    [ ! -L "$walked" ] || refuse "package $PACKAGE passes through $walked, a symbolic link: a module of its own is a real folder"
    [ -d "$walked" ] || refuse "package $PACKAGE is not a folder of this branch ($walked is not)"
  done
  mode=$(mode_of "$dir/go.mod")
  case $mode in 100644 | 100755) ;; *) refuse "package $PACKAGE has no go.mod of its own that git tracks in the branch" ;; esac
  { [ -f "$dir/go.mod" ] && [ ! -L "$dir/go.mod" ]; } || refuse "$dir/go.mod is not a regular file in the checkout"
fi

echo "golden-update: go-version-file $GO_VERSION_FILE${PREPARE:+; prepare $PREPARE}${OWN_MODULE:+; own-module $OWN_MODULE}"
