# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when age ends green with a file of another size: red with the one line, and no file.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  seal_setup
  note FuzzA
  printf '%s\n' 'printf x >>"$5"' >>"$seen/age/age"
  tar -czf "$seen/age.tar.gz" -C "$seen" age/age
  seal
  want_refused "a sealed file one byte too long"
}
break_file=go-lib/fuzz-seal.sh
break_from=' = "$sealed_bytes" ] || exit 1'
break_to=' = "$sealed_bytes" ] || true'
