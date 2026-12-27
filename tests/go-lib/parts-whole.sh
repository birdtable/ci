# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A packed job runs the packages split.sh did not share in one go test a module, with no -run, and a shared one
# by -run, its own share alone. ./b is shared by two jobs and holds a TestSame, as the whole ./a and ./c do: each
# runs once. The log line and the record count every test of a call without -run. What is listed still comes
# from go test -list: a test go never ran, in a whole package, is one the parts check finds.

# go lists and runs the tests of $TESTS, "<package> <test>" a line, "-" for a package with none; it never
# runs $DROP, "<package> <test>".
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
echo "$*" >>"$CALLS"
list=0 re= prev= pkgs=()
for a in "$@"; do
  [ "$prev" = -run ] && re=$a
  case $a in -list) list=1 ;; example.com/*) pkgs+=("$a") ;; esac
  prev=$a
done
ev() { echo "{\"Action\":\"$1\",\"Package\":\"$2\"${3:+,\"Test\":\"$3\"}}"; }
if [ "$list" = 1 ]; then
  while read -r p t; do
    case " $* " in *" ./${p#example.com/} "*) ;; *) continue ;; esac
    [ "$t" = - ] && t="?   $p [no test files]"
    echo "{\"Action\":\"output\",\"Package\":\"$p\",\"Output\":\"$t\\n\"}"
  done <"$TESTS"
  exit 0
fi
for p in ${pkgs[@]+"${pkgs[@]}"}; do
  while read -r q t; do
    [ "$q" = "$p" ] && [ "$t" != - ] || continue
    [ "$q $t" != "${DROP:-}" ] || continue
    [ -z "$re" ] || [[ $t =~ $re ]] || continue
    ev run "$p" "$t"
    ev pass "$p" "$t"
  done <"$TESTS"
  ev pass "$p"
done'

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b ./c ./none","shares":[{"pkg":"./b","k":1,"of":2}]},
{"runner":"macos-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2}]}]'

job() { # $1 the job's number, $2... NAME=value more
  local i=$1
  shift
  run go-lib/test.sh PART="$i" PARTS=2 PACKED=true POLL=1 PART_KIND=os-leg PART_RUNNER=macos-latest CI_DOMAIN=size \
    "CI_PKGS=$(jq -r --argjson i "$i" '.[$i - 1].pkgs' <<<"$legs" | tr -d '\r')" \
    "SHARES=$(jq -c --argjson i "$i" '.[$i - 1].shares' <<<"$legs" | tr -d '\r')" \
    "CI_TEST_JSON=$work/ev$i.json" "CI_PARTS_JSON=$work/rec/$i.json" "TESTS=$work/tests" "CALLS=$work/calls$i" "$@"
  want_exit 0
}
judge() { run go-lib/parts.sh "RECORDS=$work/rec" "LEG_JOBS=$legs" 'REACHED={"macos-latest":["./a","./b","./c","./none"]}' "TIMES_OUT=$work/times.json"; }

check() {
  local n shared whole
  put tests 'example.com/a TestSame' 'example.com/a TestA' 'example.com/b TestSame' 'example.com/b TestB1' \
    'example.com/b TestB2' 'example.com/b TestB3' 'example.com/b TestB4' 'example.com/c TestSame' 'example.com/none -'
  stub_cmd go "$go_stub"
  job 1
  n=$(jq '[.ran[] | select(.[0] == "example.com/b")] | length' "$work/rec/1.json" | tr -d '\r')
  want_says "part 1 of 2: $((3 + n)) of the 8 listed tests"
  whole=$(grep -v -e ' -list ' -e ' -run ' "$work/calls1")
  [ "$whole" = 'test -json -count=1 -shuffle=on -timeout 600s example.com/a example.com/c example.com/none' ] ||
    fail "want the whole packages in one go test with no -run, got '$whole'"
  shared=$(grep -e ' -run ' "$work/calls1")
  case $shared in *' example.com/b') ;; *) fail "want a -run for the shared package alone, got '$shared'" ;; esac
  job 2
  want_says "part 2 of 2: $((5 - n)) of the 5 listed tests"
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 2 jobs over 4 reached packages, 8 tests listed, 8 runs: 8 passed, 0 failed, 0 skipped'

  # go never ran one test of a whole package, though its name ran in two others.
  job 1 'DROP=example.com/c TestSame'
  judge
  want_exit 1
  want_says 'ran in no job (1): example.com/c TestSame'
}
break_file=go-lib/part.sh
# The break lists what ran, not what go test -list gave: a test that did not run is then on no list.
break_from='       listed: $plan[0].listed,'
break_to='       listed: ([$t[] | select(.Action == "run") | [.Package, .Test]] | unique),'
