# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The times file comes from the cache, so split takes it as data and only in its one shape: an object of
# runner -> ./folder -> non-negative seconds, at most 1 MiB. A good file moves the work (./kern, slow on
# main, is shared); a malformed one, or one too big, is ignored whole with a line saying why, and time
# weighs by size (./gate, the most test bytes, is shared). Either way each package is planned once, and the
# reason output is the changes reason with, when the file was ignored, the line saying why.
shared() { # $1 the package the shares must be of, $2 what it says
  want_jq split "[.[\"macos-latest\"].jobs[].shares[].pkg] | unique == [\"$1\"]" "$2"
  want_jq reached '.["macos-latest"] == ["./cli","./eng","./eng/sub","./gate","./kern"]' "$2: the reached packages"
}
reason_has() { # $1 a line the reason output must hold, $2, when given, wants no such line
  local got
  got=$(awk '/^reason<</ { d = substr($0, 9); on = 1; next } on && $0 == d { on = 0 } on' "$out_dir/output")
  if grep -qxF -- "$1" <<<"$got"; then
    [ -z "${2:-}" ] || fail "reason: want no line '$1', got '$(tr '\n' '|' <<<"$got")'"
  else
    [ -n "${2:-}" ] || fail "reason: want a line '$1', got '$(tr '\n' '|' <<<"$got")'"
  fi
}
check() {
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
  local in=(TEST=true 'DOMAINS=["engine","cli","gate","rest"]' 'OS=["ubuntu-latest","macos-latest"]' UNIT=true
    'SPLIT={"macos":{"by":"time","parts":2}}' TIMES=times.json 'REASON=changed: kern/a_test.go')
  local good='"./kern":1000,"./eng":1,"./eng/sub":1,"./cli":1,"./gate":1'

  put times.json "{\"macos-latest\":{$good}}"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  shared ./kern 'good times'
  want_says '5 of 5 packages have a time on main'
  reason_has 'changed: kern/a_test.go'
  reason_has 'split: the times file is not a JSON object of runner to ./folder to seconds, so it is ignored and time weighs by size' none

  local bad
  for bad in "{\"macos-latest\":{$good,\"./old\":-1}}" "{\"macos-latest\":{$good,\"./old\":\"9\"}}" \
    "{\"macos-latest\":{$good,\"old\":9}}" "{\"macos-latest\":[$good]}" "[{\"macos-latest\":{$good}}]" '{"macos-latest":"x"}' \
    "{\"macos-latest\":{$good}" 'echo pwned'; do
    put times.json "$bad"
    run go-lib/split.sh "${in[@]}"
    want_exit 0
    shared ./gate "times $bad"
    want_says 'the times file is not a JSON object of runner to ./folder to seconds, so it is ignored and time weighs by size'
    want_summary 'the times file is not a JSON object of runner to ./folder to seconds'
    reason_has 'changed: kern/a_test.go'
    reason_has 'split: the times file is not a JSON object of runner to ./folder to seconds, so it is ignored and time weighs by size'
  done

  jq -nc '{"macos-latest": ([range(100000) | {key: "./p\(.)", value: 1}] | from_entries)}' >"$work/times.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  shared ./gate 'times over the cap'
  want_says 'the times file is over 1048576 bytes, so it is ignored and time weighs by size'
  reason_has 'split: the times file is over 1048576 bytes, so it is ignored and time weighs by size'

  rm -f "$work/times.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  shared ./gate 'no times'
  want_says '0 of 5 packages have a time on main'
}
break_file=go-lib/split.sh
break_from='(.value | type == "number" and . >= 0 and (isinfinite | not))'
break_to='(.value | type == "number" or type == "string")'
