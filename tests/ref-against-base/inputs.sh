# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# inputs.sh, as text: a plain call is green; an empty command or marker, a marker or end grep -E cannot
# compile, a ref or base that is not a plain branch, tag or commit (a leading - or /, .., //, a trailing
# /, a quote, a backtick, a space, a $), a name, title or fixtures key outside its charset, a fixtures
# hash with no key or on two lines, and a go-version-file outside the repository are each refused, naming
# the input, before gh is called.
inputs() { # $@ NAME=value over a plain call
  run ref-against-base/inputs.sh RESOLVE=false 'COMMAND=go test ./...' 'MARKER=^budget:$' END= REF=feature/x_1.2 \
    BASE=main TITLE='budget, ref against base' NAME=budget FIXTURES_KEY=budget-fixtures FIXTURES_HASH='testdata/**' \
    GO_VERSION_FILE=go.mod "$@"
}
refused() { # $1 a want_says fragment
  want_exit 1
  want_says "::error title=ref-against-base::$1"
}
check() {
  stub_cmd gh 'echo "gh called: $*" >&2; exit 9'
  inputs
  want_exit 0
  want_not_says 'gh called'
  inputs REF=0123456789abcdef0123456789abcdef01234567 BASE=v1.2.3 'END=^end$' FIXTURES_KEY= FIXTURES_HASH= GO_VERSION_FILE=
  want_exit 0

  for bad in '' '   ' "$(printf '\n\t')"; do
    inputs "COMMAND=$bad"
    refused 'command is empty'
  done
  inputs MARKER=
  refused 'marker is empty'
  inputs 'MARKER=('
  refused 'marker is not an extended regular expression'
  inputs 'END=[a'
  refused 'end is not an extended regular expression'

  for side in REF BASE; do
    lower=$(tr '[:upper:]' '[:lower:]' <<<"$side")
    for bad in '' -x /x x/ a//b a..b 'a b' "a'b" 'a`b' 'a$b' 'a;b' 'a:b' 'a~1' "$(printf 'a\nb')"; do
      inputs "$side=$bad"
      refused "$lower '"
      want_says 'is not a branch, a tag or a commit'
    done
  done
  inputs 'REF=a`b'
  want_says "ref 'a?b' is not"

  for bad in '' -x .x 'a b' "$(printf 'a%.0s' {1..65})"; do
    inputs "NAME=$bad"
    refused 'name is not 1 to 64'
  done
  inputs TITLE=
  refused 'title is not one line'
  inputs "TITLE=$(printf 'a\nb')"
  refused 'title is not one line'
  for bad in 'a b' 'a/b' 'a${b}'; do
    inputs "FIXTURES_KEY=$bad"
    refused 'fixtures-key is not 1 to 200'
  done
  inputs FIXTURES_KEY=
  refused 'fixtures-hash is set and fixtures-key is not'
  inputs "FIXTURES_HASH=$(printf 'a\nb')"
  refused 'fixtures-hash is not one glob pattern on one line'
  for bad in /go.mod ../go.mod a/../go.mod 'go mod'; do
    inputs "GO_VERSION_FILE=$bad"
    refused 'go-version-file is not a path inside the repository'
  done
  want_not_says 'gh called'
}
break_file=ref-against-base/inputs.sh
break_from='[[ $2 != *..* ]] && '
break_to=''
