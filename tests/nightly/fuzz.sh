# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh: each fuzz target of each package runs alone for fuzztime, and a failing one is red, named
# with its package; a func that takes no *testing.F is no target; and a target that would end past
# the job's deadline is named as not reached, and is not red.
check() {
  put a/a_test.go 'package a' 'func FuzzParse(f *testing.F) {}' 'func FuzzSplit(f *testing.F) {' '}' 'func FuzzHelper(t *testing.T) {}'
  put a/a.go 'package a'
  put b/b_test.go 'package b' 'func FuzzOther(f *testing.F) {}'
  stub_cmd go '
case "$1" in
list) printf "example.com/m/a\t%s/a\nexample.com/m/b\t%s/b\n" "$PWD" "$PWD" ;;
test) echo "go $*" ; [ "$5" != "^FuzzSplit\$" ] || { echo "--- FAIL: FuzzSplit"; exit 1; } ;;
esac'
  run go-lib/fuzz.sh 'MODULES=["."]' FUZZTIME=30s MINUTES=60 VISIBILITY=private
  want_exit 1
  want_says "go test -run ^\$ -fuzz ^FuzzParse\$ -fuzztime 30s example.com/m/a"
  want_says "go test -run ^\$ -fuzz ^FuzzOther\$ -fuzztime 30s example.com/m/b"
  want_says '::error title=go-lib::fuzz: example.com/m/a FuzzSplit failed'
  want_not_says 'FuzzHelper'
  want_says 'fuzz: 3 of 3 targets fuzzed for 30s each'

  run go-lib/fuzz.sh 'MODULES=["."]' FUZZTIME=30m MINUTES=20
  want_exit 0
  want_summary 'fuzz: not reached before the job'"'"'s deadline: example.com/m/a FuzzParse example.com/m/a FuzzSplit example.com/m/b FuzzOther'
  want_says 'fuzz: 0 of 3 targets fuzzed for 30m each'
}
break_file=go-lib/fuzz.sh
break_from='    bad "fuzz: $2 $3 failed: the input is above'
break_to='    true "fuzz: $2 $3 failed: the input is above'
