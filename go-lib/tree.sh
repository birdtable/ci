#!/usr/bin/env bash
# The canary's check of the tree a caller's tests start in: it holds the caller's files and nothing of
# go-lib's. A file there would be read by a caller's test that walks its tree (go-socket's gofmt -l .
# listed go-lib's own .go files). go-lib.yml runs this when target-repository is set.
# Its page: docs/go-lib.md, "The workflow's own rules".
#
# In: the working directory, the caller's checkout, with Go on PATH. Out: one error line for the files
# git does not track, those .git/info/exclude hides among them, one for the files gofmt would change,
# and exit 1 when either is found.
set -euo pipefail
bad=0

others=$(git ls-files --others)
if [ -n "$others" ]; then
  echo "$others"
  echo "::error title=go-lib::the caller's tree holds files git does not track: they are listed above"
  bad=1
fi

unformatted=$(gofmt -l .)
if [ -n "$unformatted" ]; then
  echo "$unformatted"
  echo "::error title=go-lib::gofmt -l . over the caller's tree lists the files above"
  bad=1
fi

[ "$bad" = 0 ] && echo "go-lib: the tree holds the caller's files alone, and gofmt -l . lists none"
exit "$bad"
