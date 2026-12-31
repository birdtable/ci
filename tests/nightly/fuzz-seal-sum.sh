# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when the archive's sha256 is not the pin: age is not run, red with the one line, and no file.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  seal_setup
  note FuzzA
  stub_cmd sha256sum 'printf "%064d  %s\n" 0 "$1"'
  seal
  want_refused "an archive of another sha256"
  [ ! -e "$seen/key" ] || fail "age was run"
}
break_file=go-lib/fuzz-seal.sh
break_from=' = "$sum" ] || exit 1'
break_to=' = "$sum" ] || true'
