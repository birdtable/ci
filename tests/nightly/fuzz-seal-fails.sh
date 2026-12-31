# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh when age, tar or the fetch fails, though each leaves a whole file behind: red with the one
# line, nothing of what they print, and no file.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local d=a/testdata/fuzz/FuzzA real
  seal_setup
  input $d/00aa 100
  note FuzzA $d/00aa
  seal
  want_sealed

  cp "$stub/curl" "$seen/curl"
  printf '%s\n' "echo $word; echo $word >&2; exit 22" >>"$stub/curl"
  seal
  want_refused "a fetch that fails"
  cp "$seen/curl" "$stub/curl"

  real=$(command -v tar)
  stub_cmd tar "$real \"\$@\" || exit
case \" \$* \" in *' -cf '*) echo $word; echo $word >&2; exit 2 ;; esac"
  seal
  want_refused "a tar that fails"
  rm "$stub/tar"

  printf '%s\n' "echo $word; echo $word >&2; exit 1" >>"$seen/age/age"
  tar -czf "$seen/age.tar.gz" -C "$seen" age/age
  seal
  want_refused "an age that fails"
}
break_file=go-lib/fuzz-seal.sh
break_from='  set -e
  seal "$2"'
break_to='  seal "$2"'
