# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# golden-inputs.sh: a branch, a package and a pattern, with the optional prepare script, go-version-file,
# own-module and timeout, are accepted when plain and refused, naming the input, before anything is
# fetched: a branch that begins with - or refs/, is 7 to 40 hex characters, holds a character outside
# [A-Za-z0-9._/-], leads or trails with /, or is a name git refuses; a package that is not a ./ path with no
# .. and only [A-Za-z0-9_./-] (or ./...); an empty or multi-line pattern; a path that leaves the repository.
inputs() { # $@ NAME=value over a plain call
  run go-lib/golden-inputs.sh BRANCH=feature/x_1.2 PACKAGE=./internal/journeys 'PATTERN=^TestA$' PREPARE= \
    GO_VERSION_FILE=go.mod OWN_MODULE=false TIMEOUT_MINUTES=60 "$@"
}
refused() { # $1 a want_says fragment: the call just run is refused with it
  want_exit 1
  want_says "::error title=go-lib::golden-update: $1"
}
check() {
  inputs
  want_exit 0
  want_says "golden-update: ./internal/journeys, tests matching '^TestA\$', at the head of feature/x_1.2"
  inputs PACKAGE=./... PREPARE=ci/golden-setup.sh GO_VERSION_FILE=go.work OWN_MODULE=false TIMEOUT_MINUTES=360
  want_exit 0
  inputs PACKAGE=./plugins/ast-grep OWN_MODULE=true
  want_exit 0

  for bad in -x -; do
    inputs "BRANCH=$bad"
    refused 'branch begins with -'
  done
  for bad in refs/heads/x refs/pull/1/head refs/tags/v1; do
    inputs "BRANCH=$bad"
    refused "branch starts with refs/: give a branch's own name"
  done
  for bad in abcdef1 0123456789abcdef0123456789abcdef01234567 ABCDEF1; do
    inputs "BRANCH=$bad"
    refused "branch is 7 to 40 hex characters, a commit's name"
  done
  for bad in 'a b' 'a:b' 'a~1' 'a^' '/x' 'x/' 'x?' 'x*' 'x[1]'; do
    inputs "BRANCH=$bad"
    refused 'branch is empty or holds a character a plain branch name does not'
  done
  inputs BRANCH=
  refused 'branch is empty or holds a character'
  for bad in a..b x.lock x. a//b .x; do
    inputs "BRANCH=$bad"
    refused 'branch is not a name git takes'
  done
  inputs BRANCH=abcdef
  want_exit 0

  for bad in internal/x ../x /abs x; do
    inputs "PACKAGE=$bad"
    refused 'package is not a ./ path of this module'
  done
  for bad in ./a/../b './a b' './a;b' './a$b' './.../x' './a..b' './a*'; do
    inputs "PACKAGE=$bad"
    refused 'package holds a character a package path of this module does not'
  done
  inputs PACKAGE=./... OWN_MODULE=true
  refused 'own-module is true, and package ./... names no one module'
  for bad in yes 1 ''; do
    inputs "OWN_MODULE=$bad"
    refused 'own-module is not true or false'
  done

  inputs PATTERN=
  refused 'pattern is empty'
  inputs "PATTERN=TestA
TestB"
  refused 'pattern holds a line break'
  inputs 'PATTERN=^(TestA|TestB)$/sub$'
  want_exit 0

  for bad in /abs/x.sh ../x.sh a/../x.sh ./x.sh a/./x.sh 'a b.sh' 'a;b.sh' 'x$.sh'; do
    inputs "PREPARE=$bad"
    want_exit 1
    want_says 'golden-update: prepare '
  done
  for bad in /go.mod ../go.mod './go.mod' 'go work'; do
    inputs "GO_VERSION_FILE=$bad"
    want_exit 1
    want_says 'golden-update: go-version-file '
  done
  inputs GO_VERSION_FILE=
  refused 'go-version-file is empty'
  for bad in 0 361 abc '' 1.5 060; do
    inputs "TIMEOUT_MINUTES=$bad"
    refused 'timeout-minutes is not a number of minutes from 1 to 360'
  done
}
break_file=go-lib/golden-inputs.sh
break_from='-*) refuse "branch begins with -" ;;'
break_to='-*) ;;'
