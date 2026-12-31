# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A module's whole packages over one call's limit (PART_MAX, small here) run in two calls or more, each under the
# limit and none with -run, and every package, one with no test among them, is in exactly one of them.

# go lists one test in each package but ./none, and writes the packages of each other call as a line of $CALLS.
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
list=0 pkgs=()
for a in "$@"; do
  case $a in
  -list) list=1 ;;
  -run) echo "a call has -run: $*" >>"$NAMED" ;;
  ./none) echo "{\"Action\":\"output\",\"Package\":\"example.com/none\",\"Output\":\"?   example.com/none [no test files]\\n\"}" ;;
  ./*) echo "{\"Action\":\"output\",\"Package\":\"example.com/${a#./}\",\"Output\":\"TestIt\\n\"}" ;;
  example.com/*) pkgs+=("$a") ;;
  esac
done
[ "$list" = 1 ] || echo "${pkgs[*]}" >>"$CALLS"'

check() {
  local calls line
  stub_cmd go "$go_stub"
  put named
  run go-lib/test.sh PART=1 PARTS=1 PACKED=true 'SHARES=[]' 'CI_PKGS=./a ./b ./c ./d ./none' POLL=0.1 PART_MAX=30 \
    "CALLS=$work/calls" "NAMED=$work/named"
  want_exit 0
  want_says 'part 1 of 1: 4 of the 4 listed tests'
  calls=$(($(wc -l <"$work/calls")))
  [ "$calls" -ge 2 ] || fail "want two calls or more, got $calls"
  while IFS= read -r line; do
    [ "${#line}" -le 30 ] || fail "a call's packages are over 30 bytes: $line"
  done <"$work/calls"
  [ "$(tr ' ' '\n' <"$work/calls" | sort)" = "$(printf 'example.com/%s\n' a b c d none)" ] ||
    fail "want each package in exactly one call, got '$(tr '\n' '|' <"$work/calls")'"
  [ ! -s "$work/named" ] || fail "$(<"$work/named")"
}
break_file=go-lib/part.sh
# The break puts a module's whole packages in one call, however long.
break_from='map(.pkg) | chunks[] | . as $pkgs'
break_to='map(.pkg) | . as $pkgs'
