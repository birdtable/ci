#!/usr/bin/env bash
# The file actions/setup-go reads the Go version from. A workspace with no root go.mod names it in
# go.work, so go.work stands in for the default go.mod there. A file the caller named is taken as is.
# In (environment): DIR (the working directory), FILE (the go-version-file input).
# Out ($GITHUB_OUTPUT): file=<name, in DIR>.
set -euo pipefail
file=${FILE:-go.mod}
if [ "$file" = go.mod ] && [ ! -f "${DIR:-.}/go.mod" ] && [ -f "${DIR:-.}/go.work" ]; then
  file=go.work
fi
echo "setup-go-lib: the Go version is read from $file"
echo "file=$file" >>"$GITHUB_OUTPUT"
