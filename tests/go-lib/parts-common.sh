# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Shared by the cases of a packed job that runs whole packages beside a share of another (parts-whole.sh and
# parts-one-call*.sh): a go that lists and runs the tests of $TESTS, the job, and the parts check on its record.

# $TESTS is "<package> <test>" a line, "-" for a package with no test file. The stub never runs $DROP,
# "<package> <test>", and lists $HIDE, "<package> <test>", as the line $SHOWN, which is text of a JSON string.
# Each call but go list is a line of $CALLS.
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
    [ "$t" = - ] && t="?   \\t$p\\t[no test files]"
    [ "$p $t" = "${HIDE:-}" ] && t=$SHOWN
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

# job runs one job of $legs, split.sh's jobs, on the tests in the file tests; its calls go to calls<job>.
job() { # $1 the job's number, $2... NAME=value more
  local i=$1
  shift
  rm -f "$work/calls$i"
  run go-lib/test.sh PART="$i" PARTS=2 PACKED=true POLL=0.1 PART_KIND=os-leg PART_RUNNER=macos-latest CI_DOMAIN=size \
    "CI_PKGS=$(jq -r --argjson i "$i" '.[$i - 1].pkgs' <<<"$legs" | tr -d '\r')" \
    "SHARES=$(jq -c --argjson i "$i" '.[$i - 1].shares' <<<"$legs" | tr -d '\r')" \
    "CI_TEST_JSON=$work/ev$i.json" "CI_PARTS_JSON=$work/rec/$i.json" "TESTS=$work/tests" "CALLS=$work/calls$i" "$@"
  want_exit 0
}
judge() { # the parts check on the records of $legs
  run go-lib/parts.sh "RECORDS=$work/rec" "LEG_JOBS=$legs" "TIMES_OUT=$work/times.json" \
    "REACHED=$(jq -c '{"macos-latest": ([.[].pkgs | split(" ")[]] | unique)}' <<<"$legs" | tr -d '\r')"
}
# calls_of prints the calls of job $1 that ran tests, each as its packages, sorted, with "named: " before them
# when the call has a -run.
calls_of() {
  local line named
  grep -v -e ' -list ' "$work/calls$1" | while IFS= read -r line; do
    case $line in *' -run '*) named='named: ' ;; *) named= ;; esac
    printf '%s%s\n' "$named" "$(tr ' ' '\n' <<<"$line" | grep '^example\.com/' | sort | tr '\n' ' ')"
  done
}
want_calls() { # $1 the job, $2... its calls, in order, as calls_of prints them
  local got want
  got=$(calls_of "$1")
  want=$(printf '%s \n' "${@:2}")
  [ "$got" = "$want" ] || fail "job $1: want the go test calls '$(tr '\n' '|' <<<"$want")', got '$(tr '\n' '|' <<<"$got")'"
}
