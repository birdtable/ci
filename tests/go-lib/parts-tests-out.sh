# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# TESTS_OUT gets each runner's seconds a test for split's deal: of each package the tests of 1 s and more, and the
# sum of the shorter ones as rest. A test two domains ran has the mean, a race job's seconds are left out, and the
# output tests says whether the file holds a time (the nightly's save reads it). split.sh takes the file as it is.
record() { # $1 the record's number, $2 kind, $3 domain, $4 part, $5 the domain's listed tests, $6 its own tests' seconds
  put "rec/$1.json" "$(jq -n -c --arg kind "$2" --arg domain "$3" --argjson part "$4" --argjson listed "$5" --argjson tests "$6" '
    {kind: $kind, state: "success", runner: "ubuntu-latest", domain: $domain, part: $part, parts: 2, packed: false, tests: $tests, listed: $listed,
     ran: [$tests | to_entries[] | .key as $p | .value | keys[] | [$p, .]], passed: 1, failed: 0, skipped: 0}')"
}
unit='[{"runner":"ubuntu-latest","domain":"all","part":1,"parts":2},{"runner":"ubuntu-latest","domain":"all","part":2,"parts":2},{"runner":"ubuntu-latest","domain":"more","part":1,"parts":2},{"runner":"ubuntu-latest","domain":"more","part":2,"parts":2}]'

check() {
  local all='[["./a","TestA"],["./a","TestB"],["./a","TestC"],["./b","TestX"],["./b","TestY"]]' more='[["./b","TestX"]]'
  record 1 unit all 1 "$all" '{"./a":{"TestA":1,"TestB":0.994,"TestC":12.346}}'
  record 2 unit all 2 "$all" '{"./b":{"TestX":3,"TestY":0.25}}'
  record 3 unit more 1 "$more" '{"./b":{"TestX":5}}'
  record 4 unit more 2 "$more" '{}'
  record 5 race all 1 "$all" '{"./a":{"TestA":99}}'
  run go-lib/parts.sh "RECORDS=$work/rec" "UNIT_JOBS=$unit" "TESTS_OUT=$work/tests.json"
  want_exit 0
  jq -e '. == {"ubuntu-latest": {"./a": {tests: {TestA: 1, TestC: 12.35}, rest: 0.99}, "./b": {tests: {TestX: 4}, rest: 0.25}}}' \
    >/dev/null "$work/tests.json" ||
    fail "TESTS_OUT: want ./a TestA 1, TestC 12.35, rest 0.99, and ./b TestX 4, rest 0.25, got '$(cat "$work/tests.json")'"
  want_out tests true

  put a/a_test.go "$(printf 'package a // %0400d' 0)"
  put b/b_test.go 'package b'
  run go-lib/split.sh TEST=true UNIT=true 'DOMAINS=["all"]' 'DOMAIN_PKGS={"all":"./a ./b"}' 'OS=["ubuntu-latest"]' \
    'SPLIT={"linux":{"by":"time","parts":2}}' TEST_TIMES=tests.json
  want_exit 0
  want_says 'ubuntu-latest: 2 tests of 1 shared packages dealt by their time on main, 0 more by the hash'

  # Records of a go-lib that kept no seconds a test, and then none at all.
  rm -r "$work/rec"
  put rec/1.json '{"kind":"unit","runner":"ubuntu-latest","domain":"all","part":1,"parts":2,"listed":[],"ran":[],"passed":0,"failed":0,"skipped":0}'
  run go-lib/parts.sh "RECORDS=$work/rec" "UNIT_JOBS=$unit" "TESTS_OUT=$work/tests.json"
  want_out tests false
  rm "$work/rec/1.json"
  run go-lib/parts.sh "RECORDS=$work/rec" "UNIT_JOBS=$unit" "TESTS_OUT=$work/tests.json"
  want_out tests false
}
break_file=go-lib/parts.sh
# The break lists every test, however short.
break_from='{tests: (map(select(.value >= 1)'
break_to='{tests: (map(select(.value >= 0)'
