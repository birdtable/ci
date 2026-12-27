# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: a rebuild that is not there is red unless the matrix declares its row built once; a row built
# once is never concluded from the missing folder. With no matrix, or one that is not, nothing is declared: red.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  local rows
  notes
  builds
  engines
  rm -rf "$work/engines/engine-rebuild-windows_amd64"
  stage ENGINES=engines
  want_exit 1
  want_says 'check: engine windows_amd64: rebuild left no files'
  want_out assets '<unset>'

  # Another row declared does not declare this one.
  engines
  rm -rf "$work/engines/engine-rebuild-linux_amd64" "$work/engines/engine-rebuild-windows_amd64"
  stage ENGINES=engines "ROWS=$windows_once"
  want_exit 1
  want_says 'check: engine linux_amd64: rebuild left no files'

  for rows in '' '{}' 'windows_amd64' '[] []'; do
    stage ENGINES=engines "ROWS=$rows"
    want_exit 1
    want_says 'check: ROWS is not the matrix release-settings.sh wrote'
  done
}
break_file=go-lib/release-check.sh
break_from='[ -d "$ENGINES/engine-rebuild-$t" ] || refuse "engine $t: rebuild left no files"'
break_to='[ -d "$ENGINES/engine-rebuild-$t" ] || continue'
