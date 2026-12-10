# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The canary's tree check: green on a tree of the caller's own files; red on a file git does not track,
# one .git/info/exclude hides among them, and on a file gofmt would change, such as one with CRLF ends.
check() {
  put a.go 'package a'
  commit_work base >/dev/null
  run go-lib/tree.sh
  want_exit 0
  want_says "go-lib: the tree holds the caller's files alone"

  put .birdtable-ci/main.go 'package main'
  put .git/info/exclude '/.birdtable-ci/'
  run go-lib/tree.sh
  want_exit 1
  want_says '.birdtable-ci/main.go'
  want_says "the caller's tree holds files git does not track"

  in_work rm .birdtable-ci/main.go
  printf 'package a\r\n' >"$work/a.go"
  run go-lib/tree.sh
  want_exit 1
  want_says "gofmt -l . over the caller's tree lists the files above"
}
break_file=go-lib/tree.sh
break_from='others=$(git ls-files --others)'
break_to='others=$(git ls-files --others --exclude-standard)'
