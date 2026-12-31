# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an archives that is not one plain folder name is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local a
  answers "$public"
  for a in '' a/b ../up /tmp/a 'a b' 'a*' 'a$b' $'a\nb' 'é'; do
    guard v1.4.0 "ARCHIVES=$a"
    refused "guard: refused: archives is '"
    want_says 'not one folder name of [A-Za-z0-9._-]'
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[[ $archives =~ ^[A-Za-z0-9._-]+$ ]]'
break_to='true'
