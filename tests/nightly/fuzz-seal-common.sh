# shellcheck shell=bash disable=SC2016,SC2120,SC2154
# A checkout of one package, example.com/m/a, with fuzz.sh's notes of its failing targets, for
# fuzz-seal.sh's cases. The release of age is a stub's: curl gives an archive with an age that writes its
# input and 3745 bytes more, as age does for this kind of key, and keeps the tar it was given and the key;
# sha256sum gives the script's own pin. The key has the right form and is nobody's. word stands for an
# input: the log and the summary must not hold it.
word=quokkafenn
good_line="fuzz: the inputs are sealed for upload"
bad_line="::error title=go-lib::fuzz: the inputs could not be sealed, and none is uploaded"
key=age1tagpq1$(printf 'q%.0s' {1..2005})
seal_setup() { # the checkout, the stubs, no notes yet
  notes=0 commit='' ci=${work%/*}/ci seen=${work%/*}/seen
  mkdir -p "$ci" "$seen" "$out_dir"
  cp -R "$CI/go-lib" "$ci/"
  printf '%s\n' "$key" >"$ci/go-lib/fuzz-recipient.txt"
  put a/a_test.go 'package a'
  commit=$(commit_work one)
  mkdir -p "$seen/age"
  printf '#!/usr/bin/env bash\n[ "$1 $2 $4" = "-e -r -o" ] || exit 9\nprintf %%s "$3" >"%s/key"\ncp "$6" "%s/plain.tar"\n{ cat "$6"; head -c 3745 /dev/zero; } >"$5"\n' \
    "$seen" "$seen" >"$seen/age/age"
  chmod +x "$seen/age/age"
  tar -czf "$seen/age.tar.gz" -C "$seen" age/age
  stub_cmd curl 'while [ "$#" -gt 1 ]; do [ "$1" != -o ] || out=$2; shift; done
printf "%s\n" "$1" >"'"$seen"'/url"
cp "'"$seen"'/age.tar.gz" "$out"'
  stub_cmd sha256sum 'case $(uname -m) in x86_64) a=AMD64 ;; *) a=ARM64 ;; esac
printf "%s  %s\n" "$(sed -n "s/^AGE_SHA256_$a=//p" "'"$CI"'/go-lib/fuzz-seal.sh")" "$1"'
}
note() { # $1 the target, $2... the files go test added, from the checkout's root
  local target=$1 files
  shift
  files=$(for f in "$@"; do printf '%s\n' "$(cd "$work" && pwd)/$f"; done | jq -Rn '[inputs]')
  jq -cn --arg target "$target" --argjson files "$files" \
    '{package: "example.com/m/a", $target, $files}' >>"$out_dir/fuzz-notes.jsonl"
  notes=$((notes + 1))
}
input() { # $1 a file of the checkout, $2 its bytes: the word, then spaces
  mkdir -p "$(dirname "$work/$1")"
  { printf %s "$word"; head -c $(($2 - ${#word})) /dev/zero | tr '\0' ' '; } >"$work/$1"
}
seal() { # $@ more NAME=value
  local CI=$ci
  rm -f "$seen/plain.tar" "$seen/key"
  run go-lib/fuzz-seal.sh FAILED_TARGETS="$notes" REPOSITORY=birdtable/m "$@"
}
want_log() { # $1 the log's one line
  [ "$(cat "$out_dir/log")" = "$1" ] || { fail "the log: want '$1' and nothing more"; log_lines; }
  [ ! -s "$out_dir/summary" ] || fail "the summary: want nothing"
}
want_left() { # $@ what RUNNER_TEMP holds besides the harness's own files and the notes
  local left
  left=$(cd "$out_dir" && find . -mindepth 1 ! -name log ! -name output ! -name summary ! -name fuzz-notes.jsonl | LC_ALL=C sort | tr '\n' ' ')
  [ "$left" = "$*" ] || fail "RUNNER_TEMP: want '$*', got '$left'"
}
want_sealed() { # green, with the one file at its one size, and a plain tar of 8388608 bytes
  want_exit 0
  want_log "$good_line"
  want_left './fuzz-sealed ./fuzz-sealed/fuzz-inputs.age '
  local n
  n=$(wc -c <"$out_dir/fuzz-sealed/fuzz-inputs.age" | tr -d ' ')
  [ "$n" = 8392353 ] || fail "the sealed file: want 8392353 bytes, got $n"
  n=$(wc -c <"$seen/plain.tar" | tr -d ' ')
  [ "$n" = 8388608 ] || fail "the tar: want 8388608 bytes, got $n"
  [ "$(cat "$seen/key")" = "$key" ] || fail "age was given another key"
}
want_refused() { # $1 what was wrong: red, the one constant line, and no file
  local was=$failed
  failed=0
  want_exit 1
  want_log "$bad_line"
  want_left ''
  [ "$failed" = 0 ] || echo "    with $1"
  [ "$was" = 0 ] || failed=1
}
want_members() { # $@ the tar's members, in order
  local got
  got=$(tar -tf "$seen/plain.tar" | tr '\n' ' ')
  [ "$got" = "$* " ] || fail "the tar: want '$*', got '$got'"
}
want_inputs() { # $1 the manifest's inputs, as JSON
  tar -xOf "$seen/plain.tar" manifest.json | jq -e --arg commit "$commit" --argjson inputs "$1" \
    '. == {repository: "birdtable/m", $commit, $inputs}' >/dev/null ||
    fail "the manifest: want the inputs $1, got $(tar -xOf "$seen/plain.tar" manifest.json | jq -c .)"
}
