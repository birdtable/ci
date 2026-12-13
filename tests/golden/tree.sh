# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# golden-tree.sh: the checkout's files are the branch's own. The go-version-file must be a regular file git
# tracks (a folder, a link and an untracked file are refused); a prepare script must be a tracked regular
# file with mode 100755 (a script that is not executable, a link and an untracked file are refused); with
# own-module, the package must be a folder with no link in its path, holding a go.mod git tracks, so a
# plugin that is a symlink, a folder with no go.mod and a go.mod that is a link are each refused.
tree() { # $@ NAME=value
  run go-lib/golden-tree.sh GO_VERSION_FILE=go.work PREPARE=ci/setup.sh OWN_MODULE=true PACKAGE=./plugins/a "$@"
}
check() {
  put go.work 'go 1.25' 'use ./plugins/a'
  put ci/setup.sh '#!/usr/bin/env bash' 'echo set up'
  in_work chmod +x ci/setup.sh
  put ci/plain.sh '#!/usr/bin/env bash'
  put plugins/a/go.mod 'module a'
  put plugins/c/README.md 'no module here'
  put plugins/d/real.mod 'module d'
  in_work ln -s real.mod plugins/d/go.mod
  in_work ln -s a plugins/link
  put gomod/go.mod 'module g'
  in_work mkdir -p dir.work
  put dir.work/x 'x'
  in_work ln -s go.work linked.work
  commit_work 'the branch' >/dev/null
  put untracked.work 'go 1.25'
  put ci/untracked.sh '#!/usr/bin/env bash'
  in_work chmod +x ci/untracked.sh

  tree
  want_exit 0
  want_says 'golden-update: go-version-file go.work; prepare ci/setup.sh; own-module true'
  tree PREPARE= OWN_MODULE=false PACKAGE=./plugins/c GO_VERSION_FILE=gomod/go.mod
  want_exit 0

  for bad in untracked.work dir.work linked.work missing.work; do
    tree "GO_VERSION_FILE=$bad"
    want_exit 1
    want_says "golden-update: go-version-file, $bad, is not a regular file git tracks in the branch, so nothing runs"
  done

  for bad in ci/plain.sh ci/untracked.sh ci/missing.sh ci; do
    tree "PREPARE=$bad"
    want_exit 1
    want_says "golden-update: prepare, $bad, is not an executable file (mode 100755) git tracks in the branch, so nothing runs"
  done

  tree PACKAGE=./plugins/c
  want_exit 1
  want_says 'package ./plugins/c has no go.mod of its own that git tracks in the branch, so nothing runs'
  tree PACKAGE=./plugins/d
  want_exit 1
  want_says 'package ./plugins/d has no go.mod of its own that git tracks in the branch'
  tree PACKAGE=./plugins/link
  want_exit 1
  want_says 'package ./plugins/link passes through plugins/link, a symbolic link: a module of its own is a real folder'
  tree PACKAGE=./plugins/a/sub/x
  want_exit 1
  want_says 'package ./plugins/a/sub/x is not a folder of this branch (plugins/a/sub is not)'
  tree PACKAGE=./
  want_exit 1
  want_says 'own-module is true, and package ./ is the root, not a module of its own'
  tree OWN_MODULE=false PACKAGE=./plugins/link
  want_exit 0
}
break_file=go-lib/golden-tree.sh
break_from='[ "$mode" = 100755 ] ||'
break_to='[ -n "$mode" ] ||'
