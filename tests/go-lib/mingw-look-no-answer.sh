# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: an answer that does not come is red with its reason, never "nothing newer".
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local given=$CI CI=$CI gone
  for gone in release updates security token head; do
    rm -rf "$work" "$stub"
    CI=$given
    planted
    rm "$stub/web/$gone"
    look
    want_exit 1
    want_says "no answer from"
    want_no_summary "Nothing newer"
  done
}
break_file=go-lib/mingw-look.sh
break_from='say "$2: no answer from $3"'
break_to='failed=0'
