# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# parts=2 with COUNT=2 (go-nightly's count): go runs each test twice in its part, the part's record holds
# the test once, and the parts job is green; a test run in two parts is still red.

# go lists and runs the tests of $TESTS, "<package> <test>" a line; with -count=N it runs each N times.
go_stub='
list=0 re= prev= n=1 pkgs=()
for a in "$@"; do
  [ "$prev" = -run ] && re=$a
  case $a in -list) list=1 ;; -count=*) n=${a#-count=} ;; example.com/*) pkgs+=("$a") ;; esac
  prev=$a
done
ev() { echo "{\"Action\":\"$1\",\"Package\":\"$2\"${3:+,\"Test\":\"$3\"}}"; }
if [ "$list" = 1 ]; then
  while read -r p t; do
    echo "{\"Action\":\"output\",\"Package\":\"$p\",\"Output\":\"$t\\n\"}"
  done <"$TESTS"
  exit 0
fi
for p in ${pkgs[@]+"${pkgs[@]}"}; do
  while read -r q t; do
    [ "$q" = "$p" ] || continue
    [ -z "$re" ] || [[ $t =~ $re ]] || continue
    for ((i = 0; i < n; i++)); do ev run "$p" "$t"; ev pass "$p" "$t"; done
  done <"$TESTS"
  ev pass "$p"
done'

judge() {
  run go-lib/parts.sh "RECORDS=$work/rec" \
    'UNIT_JOBS=[{"runner":"ubuntu-latest","domain":"all","part":1,"parts":2},{"runner":"ubuntu-latest","domain":"all","part":2,"parts":2}]'
}

check() {
  local i
  put tests 'example.com/a TestOne' 'example.com/a TestTwo' 'example.com/b TestOne' 'example.com/b TestTwo'
  stub_cmd go "$go_stub"
  rm -rf "$work/rec"
  for i in 1 2; do
    run go-lib/test.sh PART=$i PARTS=2 COUNT=2 POLL=1 PART_KIND=unit PART_RUNNER=ubuntu-latest CI_DOMAIN=all \
      "CI_TEST_JSON=$work/ev$i.json" "CI_PARTS_JSON=$work/rec/$i.json" "TESTS=$work/tests"
    want_exit 0
  done
  judge
  want_exit 0
  want_summary '2 parts, 4 tests listed, 4 runs'
  jq -c '.part = 2' "$work/rec/1.json" >"$work/rec/2.json"
  judge
  want_exit 1
  want_says 'ran more than once'
}
break_file=go-lib/part.sh
break_from='| [.Package, .Test]] | unique),'
break_to='| [.Package, .Test]]),'
