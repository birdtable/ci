# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Shared by the cases of split's deal (split-deal*.sh and split-test-times*.sh): five packages, of which ./kern is
# slow on main, so time cuts it into shares, and ./gate has the most test bytes, so size cuts that one.
in=(TEST=true 'DOMAINS=["engine","cli","gate","rest"]' 'OS=["ubuntu-latest","macos-latest"]' UNIT=true
  'SPLIT={"macos":{"by":"time","parts":2}}' TIMES=times.json TEST_TIMES=tests.json 'REASON=changed: kern/a_test.go')
seconds='{"./kern":1000,"./eng":1,"./eng/sub":1,"./cli":1,"./gate":1}'

repo() { # the packages, the domains file and main's times a package
  stub_cmd go '
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m/eng example.com/m/eng/sub example.com/m/cli example.com/m/gate example.com/m/kern ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt 'engine eng/...' 'cli cli/...' 'gate gate/...' 'rest ...'
  put eng/a_test.go 'package eng'
  put eng/sub/a_test.go 'package sub'
  put cli/a_test.go 'package cli'
  put kern/a_test.go 'package kern'
  put gate/a_test.go "$(printf 'package gate // %0400d' 0)"
  put times.json "{\"macos-latest\":$seconds}"
}
want_shares() { # $1 the package the shares of macos-latest's two jobs must be of, once each, $2 what it says
  want_jq split "[.[\"macos-latest\"].jobs[].shares[] | [.pkg, .k, .of]] | sort == [[\"$1\",1,2],[\"$1\",2,2]]" "$2: ./${1#./} in two shares"
}
no_deal='[.["macos-latest"].jobs[].shares[] | has("deal")] | any | not'
