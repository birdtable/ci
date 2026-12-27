# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: a row that is not declared built once is red when its rebuild differs, though the two
# checksums files are the same, and though another row is declared. Nothing is staged.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  notes
  builds
  engines
  put engines/engine-rebuild-windows_amd64/engine 'windows_amd64 engine, with a timestamp'
  stage ENGINES=engines
  want_exit 1
  want_says 'the two builds of v1.4.0 differ in engine windows_amd64: that target'"'"'s engine-command does not build to the same bytes'
  want_out assets '<unset>'

  engines
  rm -rf "$work/engines/engine-rebuild-windows_amd64"
  put engines/engine-rebuild-linux_amd64/engine 'linux_amd64 engine, with a timestamp'
  stage ENGINES=engines "ROWS=$windows_once"
  want_exit 1
  want_says 'the two builds of v1.4.0 differ in engine linux_amd64: that target'"'"'s engine-command does not build to the same bytes'
  want_out assets '<unset>'
}
break_file=go-lib/release-check.sh
break_from='|| differ+=("$t")'
break_to='|| true'
