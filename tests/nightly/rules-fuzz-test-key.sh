# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The rule of go-lib/fuzz-recipient.txt: red for the key in tests/fuzz-sealed/tagtest-recipient.txt, which has
# the right form and whose private half age's own tests give.
# shellcheck source=tests/nightly/rules-fuzz-common.sh
. "$suite_dir/rules-fuzz-common.sh"
check() {
  fresh
  rules
  want_exit 0
  cp "$suite_dir/../fuzz-sealed/tagtest-recipient.txt" "$work/copy/go-lib/fuzz-recipient.txt"
  red_with "go-lib/fuzz-recipient.txt: it is age's own test key: anyone can open a file encrypted to it"
}
break_file=go-lib/rules.sh
break_from='  [ "$(printf '\''%s\n'\'' "$key" | sha256)" != "$test_line_sum" ] ||'
break_to='  true ||'
