# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The times entries restored from the cache are up to 1 MiB and more than one argument holds (128 KiB on Linux), so
# parts.sh gives them to jq on stdin: an old entry over that is read, and its other runners' times are kept.
check() {
  put rec/unit.json '{"kind":"unit","runner":"ubuntu-latest","state":"success","domain":"all","part":1,"parts":1,"packed":false,
    "times":{"./a":5},"tests":{"./a":{"TestA":5}},"listed":[["a","TestA"]],"ran":[["a","TestA"]],"passed":1,"failed":0,"skipped":0}'
  jq -n -c '{"other": ([range(100000) | {key: "./p\(.)", value: 1}] | from_entries)}' >"$work/times.json"
  jq -c '.other |= map_values({tests: {}, rest: .})' "$work/times.json" >"$work/tests.json"
  [ "$(wc -c <"$work/times.json")" -gt 1048576 ] || fail 'the old entry is not over 1 MiB'
  run go-lib/parts.sh "RECORDS=$work/rec" 'UNIT_JOBS=[{"runner":"ubuntu-latest","domain":"all","part":1,"parts":1}]' \
    'LEG_JOBS=[]' "TIMES_OUT=$work/times.json" "TESTS_OUT=$work/tests.json"
  want_exit 0
  local f
  for f in times tests; do
    jq -e '(.other | length) == 100000 and has("ubuntu-latest")' >/dev/null "$work/$f.json" ||
      fail "$f: the old runner's entry and the new one are not both there"
  done
}
break_file=go-lib/parts.sh
break_from='  printf '\''%s\n%s\n'\'' "$old" "$2" | jq -c -s '\''.[0] + .[1]'\'' >"$1"'
break_to='  jq -c --argjson old "$old" '\''$old + .'\'' <<<"$2" >"$1"'
