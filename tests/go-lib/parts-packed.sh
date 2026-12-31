# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The parts job on split's packed jobs: two jobs of macos-latest by size, ./a whole in the first, ./b in
# both as shares 1/2 and 2/2. Green when every reached package is in a job, each job's record holds its own
# packages and every listed test ran once; red on a reached package in no job, on shares that miss one,
# on a test run in no job, and on a job with no record. TIMES_OUT gets each package's time summed,
# and the output times says whether it holds one (the nightly's save reads it).
record() { # $1 part, $2 its packages (JSON), $3... tests it ran, as pkg:test
  local i=$1 pkgs=$2
  shift 2
  put "rec/$i.json" "$(jq -n -c --argjson part "$i" --argjson pkgs "$pkgs" '{kind: "os-leg", state: "success", runner: "macos-latest",
    domain: "size", part: $part, parts: 2, packed: true, pkgs: $pkgs,
    times: ($pkgs | map({key: ., value: 2}) | from_entries),
    listed: ([["x/a","TestA"],["x/b","TestB"],["x/b","TestC"]] | map(select("./" + (.[0] | ltrimstr("x/")) as $d | $pkgs | index([$d]))))
      | sort,
    ran: [$ARGS.positional[] | split(":") | ["x/" + .[0], .[1]]],
    passed: ($ARGS.positional | length), failed: 0, skipped: 0}' --args "$@")"
}
legs() { # $1 the second share of ./b's k
  printf '[{"runner":"macos-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b","shares":[{"pkg":"./b","k":1,"of":2}]},{"runner":"macos-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":%s,"of":2}]}]' "$1"
}
judge() { # $1 the reached packages (JSON), $2 the second share's k
  run go-lib/parts.sh "RECORDS=$work/rec" "LEG_JOBS=$(legs "${2:-2}")" \
    "REACHED={\"macos-latest\":${1:-[\"./a\",\"./b\"]}}" "TIMES_OUT=$work/times.json"
}

check() {
  record 1 '["./a","./b"]' a:TestA b:TestB
  record 2 '["./b"]' b:TestC
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 2 jobs over 2 reached packages, 3 tests listed, 3 runs: 3 passed, 0 failed, 0 skipped'
  [ "$(jq -c . "$work/times.json")" = '{"macos-latest":{"./a":2,"./b":4}}' ] ||
    fail "TIMES_OUT: want ./a 2 and ./b 4 (its two shares), got '$(cat "$work/times.json")'"
  want_out times true
  judge '["./a","./b","./c"]'
  want_exit 1
  want_says 'reached and in no job (1): ./c'
  judge '' 1
  want_exit 1
  want_says 'shares that do not cover their package once (1): ./b'
  record 2 '["./b"]'
  judge
  want_exit 1
  want_says 'ran in no job (1): x/b TestC'
  rm "$work/rec/2.json"
  judge
  want_exit 1
  want_says 'no record of size 2/2'
  rm "$work/rec/1.json"
  judge
  want_exit 1
  want_out times false
}
break_file=go-lib/parts.sh
break_from='  | [$reach[] | select(. as $d | ($planned | index([$d])) == null)] as $unplanned'
break_to='  | [] as $unplanned'
