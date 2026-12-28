# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The test times file comes from the cache, so split takes it as data and only in its one shape: an object of
# runner -> ./folder -> {tests: {name: seconds}, rest: seconds}. Any other is ignored whole, with a line saying why
# in the log, the summary and the reason output: the package is still cut by its time, and the hash deals its tests.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

why='split: the test times file is not a JSON object of runner to ./folder to its tests and rest in seconds, so it is ignored and the hash alone deals the tests of a shared package'
check() {
  repo
  local bad
  for bad in '{"tests":{"TestA":-1},"rest":1}' '{"tests":{"TestA":"9"},"rest":1}' '{"tests":{"TestA":9},"rest":null}' \
    '{"tests":["TestA"],"rest":1}' '{"tests":{"TestA":9}}' '{"tests":{"TestA":9},"rest":1,"more":1}' 9; do
    put tests.json "{\"macos-latest\":{\"./kern\":$bad}}"
    run go-lib/split.sh "${in[@]}"
    want_exit 0
    want_says "$why"
    want_summary "$why"
    grep -qxF -- "$why" "$out_dir/output" || fail "reason: want the line '$why'"
    want_shares ./kern "test times $bad"
    want_jq split "$no_deal" "no deal from $bad"
  done
  for bad in '{"macos-latest":{"kern":{"tests":{"TestA":9},"rest":1}}}' '{"macos-latest":[]}' '[]' '{} {}' '' '{"macos-latest":' 'echo pwned'; do
    put tests.json "$bad"
    run go-lib/split.sh "${in[@]}"
    want_exit 0
    want_says "$why"
    want_shares ./kern "test times $bad"
    want_jq split "$no_deal" "no deal from $bad"
  done
}
break_file=go-lib/split.sh
break_from='def secs: type == "number" and . >= 0 and (isinfinite | not);'
break_to='def secs: type == "number";'
