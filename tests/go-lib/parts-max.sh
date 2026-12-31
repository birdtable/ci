# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# One go test's packages and -run take at most 20000 bytes on Windows and 100000 on Linux and macOS, counted in
# bytes, and PART_MAX overrides both. A shared package's 300 tests, 30000 bytes of names, are one call on Linux
# and macOS and two or more on Windows; each call is under the limit, and together they name each test once.
go_stub='
if [ "$1" = list ]; then echo example.com; exit 0; fi
case " $* " in
*" -list "*)
  while read -r t; do echo "{\"Action\":\"output\",\"Package\":\"example.com/b\",\"Output\":\"$t\\n\"}"; done <"$TESTS"
  exit 0
  ;;
esac
prev=
for a in "$@"; do
  [ "$prev" = -run ] && printf "%s\n" "$a" >>"$CALLS"
  prev=$a
done'

batches() { # $1 the system, $2 the most bytes a call may take, $3... NAME=value more
  local os=$1 max=$2 re
  shift 2
  rm -f "$work/calls"
  run go-lib/test.sh RUNNER_OS="$os" PART=1 PARTS=1 PACKED=true 'SHARES=[{"pkg":"./b","k":1,"of":1}]' CI_PKGS=./b POLL=0.1 \
    "TESTS=$work/tests" "CALLS=$work/calls" "$@"
  want_exit 0
  while IFS= read -r re; do
    [ "$(printf '%s' "$re" | wc -c)" -le "$max" ] || fail "$os: a -run is over $max bytes"
  done <"$work/calls"
  [ "$(tr -d '^()$' <"$work/calls" | tr '|' '\n' | sort)" = "$(sort "$work/tests")" ] ||
    fail "$os: the calls do not name each test once"
  calls=$(($(wc -l <"$work/calls")))
}

check() {
  local calls i pad
  pad=$(printf '%092d' 0)
  mkdir -p "$work"
  for i in $(seq 100 399); do echo "Test_${i}_$pad"; done >"$work/tests"
  stub_cmd go "$go_stub"
  for i in Linux macOS; do
    batches "$i" 100000
    [ "$calls" -eq 1 ] || fail "$i: want one call, got $calls"
  done
  batches Windows 20000
  [ "$calls" -eq 2 ] || fail "Windows: want two calls, got $calls"
  batches Linux 10000 PART_MAX=10000
  [ "$calls" -ge 4 ] || fail "PART_MAX=10000: want four calls or more, got $calls"

  # Bytes, not characters: 150 names of 101 characters and 147 bytes are under 20000 characters and over 20000 bytes.
  pad=$(printf '%046d' 0)
  for i in $(seq 100 249); do echo "Test_${i}_${pad//0/éa}"; done >"$work/tests"
  batches Windows 20000
  [ "$calls" -eq 2 ] || fail "Windows, names of two-byte letters: want two calls, got $calls"
}
break_file=go-lib/part.sh
break_from='in Windows | msys* | cygwin*) max=20000 ;; esac'
break_to='in Windows | msys* | cygwin*) ;; esac'
