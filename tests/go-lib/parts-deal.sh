# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# split.sh deals a shared package's tests by the test times file. A job runs the tests its share is dealt and, of
# those no list names, the ones whose hash is its share's. The table is a hint, never the list of what runs: a test
# it does not name runs by the hash, a name in two lists runs once (in the later), a test that is gone is in no
# call, and a list past the number of shares is no share's. Every listed test runs once.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

deal='[["TestB2","TestTwice","TestGone"],["TestB1","TestTwice"],["TestB3"]]'
legs='[{"runner":"macos-latest","domain":"time","part":1,"parts":2,"packed":true,"pkgs":"./a ./b","shares":[{"pkg":"./b","k":1,"of":2,"deal":'$deal'}]},
{"runner":"macos-latest","domain":"time","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2,"deal":'$deal'}]}]'

want_ran() { # $1 the job, $2 the tests of ./b its record says ran, sorted
  local got
  got=$(jq -r '[.ran[] | select(.[0] == "example.com/b") | .[1]] | join(" ")' "$work/rec/$1.json" | tr -d '\r')
  [ "$got" = "$2" ] || fail "job $1 of ./b: want '$2', got '$got'"
}

check() {
  # By the hash, TestB2 of ./b is share 2 and every other test share 1.
  put tests 'example.com/a TestA' 'example.com/b TestSame' 'example.com/b TestB1' 'example.com/b TestB2' \
    'example.com/b TestB3' 'example.com/b TestTwice' 'example.com/b TestNew'
  stub_cmd go "$go_stub"
  job 1 CI_DOMAIN=time
  want_ran 1 'TestB2 TestB3 TestNew TestSame'
  job 2 CI_DOMAIN=time
  want_ran 2 'TestB1 TestTwice'
  ! grep -q TestGone "$work/calls1" "$work/calls2" || fail 'TestGone, which go test -list does not give, is in a call'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 2 jobs over 2 reached packages, 7 tests listed, 7 runs: 7 passed, 0 failed, 0 skipped'
}
break_file=go-lib/part.sh
# The break runs what the table names alone: a test it does not name is in no job.
break_from='($dealt[.test] // (hash % $sh.of + 1)) == $sh.k'
break_to='($dealt[.test] // 0) == $sh.k'
