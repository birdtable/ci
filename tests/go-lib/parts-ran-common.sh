# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Shared by parts-ran-*.sh: one packed job over ./a, whose tests are TestOne and TestTwo, and the parts check on
# its record.

# go runs each test once a -count round, and TestTwo $EXTRA times more.
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
case " $* " in
*" -list "*)
  for t in TestOne TestTwo; do
    echo "{\"Action\":\"output\",\"Package\":\"example.com/a\",\"Output\":\"$t\\n\"}"
  done
  exit 0 ;;
esac
count=1
for a in "$@"; do case $a in -count=*) count=${a#-count=} ;; esac; done
one() {
  echo "{\"Action\":\"run\",\"Package\":\"example.com/a\",\"Test\":\"$1\"}"
  echo "{\"Action\":\"pass\",\"Package\":\"example.com/a\",\"Test\":\"$1\"}"
}
for ((i = 0; i < count; i++)); do one TestOne; one TestTwo; done
for ((i = 0; i < ${EXTRA:-0}; i++)); do one TestTwo; done'

legs='[{"runner":"macos-latest","domain":"time","part":1,"parts":1,"packed":true,"pkgs":"./a","shares":[]}]'

job() { # $@ NAME=value more
  put a/a_test.go 'package a'
  stub_cmd go "$go_stub"
  run go-lib/test.sh PART=1 PARTS=1 PACKED=true 'SHARES=[]' POLL=0.1 PART_KIND=os-leg PART_RUNNER=macos-latest \
    CI_DOMAIN=time CI_PKGS=./a "CI_TEST_JSON=$work/ev.json" "CI_PARTS_JSON=$work/rec/1.json" "$@"
  want_exit 0
}
judge() {
  run go-lib/parts.sh "RECORDS=$work/rec" "LEG_JOBS=$legs" 'REACHED={"macos-latest":["./a"]}'
}
