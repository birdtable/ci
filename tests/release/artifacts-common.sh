# shellcheck shell=bash disable=SC2034,SC2154
# The artifacts of the release-artifacts.sh cases: each is a zip in down/<what>, as download-artifact with
# skip-decompress: true leaves it, and its digest is the zip's SHA-256, as upload-artifact gives it.
sum_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -c1-64; }

# zipped makes the zip $1 (in work) from the folder $2, each entry as what it is, and sets digest.
zipped() {
  command -v zip >/dev/null || { fail "zip is not on PATH"; return; }
  mkdir -p "$(dirname "$work/$1")"
  rm -f "$work/$1"
  (cd "$work/$2" && zip -qryD "$work/$1" .)
  digest=$(sum_of "$work/$1")
}

# artifact makes the artifact $2 in the folder $1, whose one file $3 holds the lines $4..., and sets digest.
artifact() {
  local zip=$1 name=$2 file=$3
  shift 3
  rm -rf "$work/src"
  put "src/$file" "$@"
  zipped "$zip/$name.zip" src
}

hold() { # $1 what, $2... NAME=value
  local what=$1
  shift
  run go-lib/release-artifacts.sh "STEP=$what" TO=held "$@"
}

fresh() { rm -rf "$work/down" "$work/held"; }

want_file() { # $1 a file in work, $2 its text
  [ "$(cat "$work/$1" 2>/dev/null)" = "$2" ] || fail "$1: want '$2', got '$(cat "$work/$1" 2>&1)'"
}
want_none() { # nothing was unpacked
  [ ! -e "$work/held" ] || fail "files were put in TO: $(cd "$work" && find held | tr '\n' ' ')"
}

none=0000000000000000000000000000000000000000000000000000000000000000
