# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz-minutes, the fuzz job's limit, is a whole number from 10 to 180: both ends pass, and so does
# none given (60). One past either end, a fraction and a word are each refused.
check() {
  local n
  for n in 181 9 0 60.5 060 1000 long; do
    run go-lib/settings.sh FUZZ_MINUTES="$n"
    want_exit 1
    want_says "go-lib: refused: fuzz-minutes is '$n', which is not a whole number from 10 to 180"
  done
  for n in 10 60 180 ''; do
    run go-lib/settings.sh FUZZ_MINUTES="$n"
    want_exit 0
  done
}
break_file=go-lib/settings.sh
break_from='  refuse "fuzz-minutes is '
break_to='  true "fuzz-minutes is '
