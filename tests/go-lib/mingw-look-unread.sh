# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: an answer that cannot be read is red with its reason.
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local CI=$CI
  planted
  echo '<html>busy</html>' | xz >"$stub/web/security"
  look
  want_exit 1
  want_says "is no package index, so it cannot be read"
  want_no_summary "Nothing newer"

  echo '<html>busy</html>' >"$stub/web/security"
  look
  want_exit 1
  want_says "is no xz file"

  held security
  digest 'sha256:short'
  look
  want_exit 1
  want_says "no digest that can be read"
}
break_file=go-lib/mingw-look.sh
break_from="! grep -q '^Package: ' \"\$tmp/\$1.all\""
break_to='false'
