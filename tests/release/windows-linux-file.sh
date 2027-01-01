# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# mingw.sh: a line of go-lib/mingw.txt that it does not know, a second image or snapshot, and a file with no
# package are refused. The file as it is names seven packages.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI file good line sum named
  windows_linux
  file=$CI/go-lib/mingw.txt
  good=$(cat "$file")
  sum=$(sum_of </dev/null)
  for line in "package 00 pool/main/m/mingw-w64/x_1_all.deb" "package $sum pool/main/../x/x_1_all.deb" \
    "package $sum http://example.com/x_1_all.deb" "image $image" "snapshot 20260102T030405Z" other; do
    printf '%s\n' "$good" "$line" >"$file"
    container
    want_exit 1
    want_says "go-lib/mingw.txt holds a line that is no image, snapshot or package, or a second image or snapshot: '$line'"
    want_not_says "docker run"
  done
  grep -v '^package' <<<"$good" >"$file"
  container
  want_exit 1
  want_says "go-lib/mingw.txt lacks its image, its snapshot or its packages"

  named=$(grep -cE '^package [0-9a-f]{64} pool/(updates/)?main/' "$root/go-lib/mingw.txt") || true
  [ "$named" = 7 ] || fail "go-lib/mingw.txt names $named packages, not seven"
}
break_file=go-lib/mingw.sh
break_from='      refuse "go-lib/mingw.txt holds a line'
break_to='      : "go-lib/mingw.txt holds a line'
