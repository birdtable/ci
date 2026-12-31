# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test go never ran, in a package a packed job runs whole, is one the parts check finds: the record lists what
# go test -list gave, not what ran. Whole packages alone, so nothing but the dropped test can turn the check
# red: with every test run it is green, under the planted break too. ./a runs a test of the same name.

# go lists and runs the tests of $TESTS, "<package> <test>" a line; it never runs $DROP, "<package> <test>".
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
list=0
for a in "$@"; do [ "$a" = -list ] && list=1; done
while read -r p t; do
  case " $* " in *" ./${p#example.com/} "* | *" $p "*) ;; *) continue ;; esac
  if [ "$list" = 1 ]; then
    echo "{\"Action\":\"output\",\"Package\":\"$p\",\"Output\":\"$t\\n\"}"
  elif [ "$p $t" != "${DROP:-}" ]; then
    echo "{\"Action\":\"run\",\"Package\":\"$p\",\"Test\":\"$t\"}"
    echo "{\"Action\":\"pass\",\"Package\":\"$p\",\"Test\":\"$t\"}"
  fi
done <"$TESTS"
[ "$list" = 1 ] || for a in "$@"; do
  case $a in example.com/*) echo "{\"Action\":\"pass\",\"Package\":\"$a\"}" ;; esac
done'

leg='[{"runner":"macos-latest","domain":"size","part":1,"parts":1,"packed":true,"pkgs":"./a ./c","shares":[]}]'

round() { # $1... NAME=value more: the one packed job, then the parts check on its record
  run go-lib/test.sh PART=1 PARTS=1 PACKED=true 'SHARES=[]' POLL=0.1 PART_KIND=os-leg PART_RUNNER=macos-latest \
    CI_DOMAIN=size 'CI_PKGS=./a ./c' "CI_TEST_JSON=$work/ev.json" "CI_PARTS_JSON=$work/rec/1.json" "TESTS=$work/tests" "$@"
  want_exit 0
  run go-lib/parts.sh "RECORDS=$work/rec" "LEG_JOBS=$leg" 'REACHED={"macos-latest":["./a","./c"]}' "TIMES_OUT=$work/times.json"
}

check() {
  put tests 'example.com/a TestSame' 'example.com/a TestA' 'example.com/c TestSame' 'example.com/c TestC'
  stub_cmd go "$go_stub"
  round
  want_exit 0
  want_summary '4 tests listed, 4 runs: 4 passed, 0 failed, 0 skipped'
  round 'DROP=example.com/c TestSame'
  want_exit 1
  want_says 'ran in no job (1): example.com/c TestSame'
}
break_file=go-lib/part.sh
# The break lists what ran: the dropped test is then on no list, and the check is green without it.
break_from='       listed: $plan[0].listed,'
break_to='       listed: ([$t[] | select(.Action == "run") | [.Package, .Test]] | unique),'
