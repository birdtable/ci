# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: another digest of the image's tag is red, with both.
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local CI=$CI
  planted
  digest "$new"
  look
  want_exit 1
  want_says "newer image: buildpack-deps:trixie $old -> $new"
}
break_file=go-lib/mingw-look.sh
break_from='elif [ "$now" != "$held" ]; then'
break_to='elif false; then'
