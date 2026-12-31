# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# parts=3: between them the three jobs run every listed test exactly once, a test two packages share
# included, and a test added leaves each other test in its part. PARTS=1 is the run with no parts.

# go lists and runs the tests of $TESTS, "<package> <test>" a line, "-" for a package with none.
go_stub='
echo "$*" >>"$CALLS"
list=0 re= prev= pkgs=()
for a in "$@"; do
  [ "$prev" = -run ] && re=$a
  case $a in -list) list=1 ;; example.com/*) pkgs+=("$a") ;; esac
  prev=$a
done
ev() { echo "{\"Action\":\"$1\",\"Package\":\"$2\"${3:+,\"Test\":\"$3\"}}"; }
if [ "$list" = 1 ]; then
  if [ -n "${LISTFAIL:-}" ]; then
    echo "{\"Action\":\"build-output\",\"Output\":\"::error::planted vet line\\n\"}"
    exit 1
  fi
  while read -r p t; do
    [ "$t" = - ] && t="?   $p [no test files]"
    echo "{\"Action\":\"output\",\"Package\":\"$p\",\"Output\":\"$t\\n\"}"
  done <"$TESTS"
  exit 0
fi
for p in ${pkgs[@]+"${pkgs[@]}"}; do
  while read -r q t; do
    [ "$q" = "$p" ] && [ "$t" != - ] || continue
    [ -z "$re" ] || [[ $t =~ $re ]] || continue
    ev run "$p" "$t"
    ev pass "$p" "$t"
  done <"$TESTS"
  ev pass "$p"
done'

# three runs the three parts and prints "<part> <package> <test>" for each test run.
three() {
  local i
  for i in 1 2 3; do
    run go-lib/test.sh PART=$i PARTS=3 POLL=0.1 PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=all \
      "CI_TEST_JSON=$work/ev$i.json" "CI_PARTS_JSON=$work/rec$i.json" "TESTS=$work/tests" "CALLS=$work/calls"
    want_exit 0
    jq -r --arg i "$i" '.ran[] | "\($i) \(.[0]) \(.[1])"' "$work/rec$i.json" | tr -d '\r' >>"$work/$1"
  done
}

check() {
  local n tests=()
  for n in a b c d e f g h; do
    tests+=("example.com/a Test$n" "example.com/b Test$n")
  done
  put tests "${tests[@]}" 'example.com/none -'
  stub_cmd go "$go_stub"
  three first
  [ "$(cut -d' ' -f2- "$work/first" | sort)" = "$(grep -v ' -$' "$work/tests" | sort)" ] ||
    fail "the three parts: want each listed test once, got '$(cut -d' ' -f2- "$work/first" | sort | tr '\n' '|')'"
  [ "$(cut -d' ' -f1 "$work/first" | sort -u | wc -l)" -eq 3 ] || fail "want every part to run a test"
  [ "$(grep -c -- 'example.com/none' "$work/calls")" -eq 1 ] || fail 'want the package with no test run once, in one part'

  put tests "${tests[@]}" 'example.com/a TestAdded' 'example.com/none -'
  three second
  [ "$(grep -v ' TestAdded$' "$work/second" | sort)" = "$(sort "$work/first")" ] ||
    fail 'a test added moved another to another part'

  run go-lib/test.sh PART=1 PARTS=3 POLL=0.1 LISTFAIL=1 "TESTS=$work/tests" "CALLS=$work/calls"
  want_exit 0
  want_out status 1
  want_says "| ::error::planted vet line"

  : >"$work/calls"
  run go-lib/test.sh PART=1 PARTS=1 POLL=0.1 "TESTS=$work/tests" "CALLS=$work/calls"
  want_exit 0
  [ "$(cat "$work/calls")" = 'test -json -count=1 -shuffle=on -timeout 600s ./...' ] ||
    fail "PARTS=1: want today's one call, got '$(tr '\n' '|' <"$work/calls")'"
}
break_file=go-lib/part.sh
break_from='else part_of == $part end) | .test] as $mine'
break_to='else part_of <= $part end) | .test] as $mine'
