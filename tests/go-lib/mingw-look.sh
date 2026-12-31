# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: nothing newer is green, and each package and the image is named as read.
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local CI=$CI p
  planted
  look
  want_exit 0
  for p in 'alpha, held at 1.0-1' 'gcc-mingw, held at 14.2.0-9+b1' 'g++-mingw, held at 14.2.0-9'; do
    want_says "$p: Debian 13's release has"
  done
  want_says "the image buildpack-deps:trixie is still $old"
  want_summary "Nothing newer than go-lib/mingw.txt: its 3 packages and its image."
  want_not_says "::error"
}
break_file=go-lib/mingw-look.sh
break_from='gt "$2"'
break_to='ne "$2"'
