# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-modules.sh, with go and curl stubbed. fetch: refused unless the repository is private, and a
# token minted all the same is revoked; go mod download gets the token through git's http extraheader
# for the caller's organization, in GIT_CONFIG_* alone, never in a command's arguments, and GOPRIVATE
# names the listed repositories alone; the token is revoked (DELETE /installation/token, the header
# on curl's stdin, never in its arguments) whether the download passed or not, on a refusal and on a
# TERM while go runs, and red unless GitHub answers 204; only the listed repositories' download
# folders are copied, never cache/vcs; nothing is written to GITHUB_OUTPUT or GITHUB_ENV, and the
# token is in no log line and no copied file. A copy that holds the token, a listed repository go.mod
# does not require, a failed download and an empty token (no secret passed) are refused. A name with
# an upper-case letter is spelt as the module cache spells it. use: the copy is put into the module
# cache go env names, and GITHUB_ENV gets GOPRIVATE, GONOPROXY and GONOSUMDB on the listed
# repositories and no GOPROXY; a copy that lacks a repository is refused.
tok=ghs_0123456789abcdefTOKEN
basic=$(printf 'x-access-token:%s' "$tok" | base64 | tr -d '\n')
stubs() { # go: makes the modules GOPRIVATE names; curl: answers $stub/code (204 by default)
  mkdir -p "$stub"
  rm -f "$stub/go-env" "$stub/calls" "$stub/stdin" "$stub/go-fails" "$stub/go-leaks" "$stub/go-term"
  echo 204 >"$stub/code"
  stub_cmd go "printf 'ARGS=%s\nGOPRIVATE=%s\nKEY_0=%s\nVALUE_0=%s\nCOUNT=%s\n' \"\$*\" \"\$GOPRIVATE\" \"\$GIT_CONFIG_KEY_0\" \"\$GIT_CONFIG_VALUE_0\" \"\$GIT_CONFIG_COUNT\" >'$stub/go-env'
[ ! -e '$stub/go-term' ] || { kill -TERM \$PPID; sleep 5; exit 0; }
[ ! -e '$stub/go-fails' ] || { echo \"go: github.com/birdtable/corelib: git ls-remote: \$GIT_CONFIG_VALUE_0: exit status 128\"; exit 1; }
IFS=, read -ra ps <<<\"\$GOPRIVATE\"
for p in \"\${ps[@]}\" github.com/birdtable/corelib/ui github.com/golang/text; do
  e=\$(printf '%s' \"\$p\" | sed 's/[A-Z]/!&/g' | tr 'A-Z' 'a-z')
  d=\$GOMODCACHE/cache/download/\$e/@v
  mkdir -p \"\$d\" && echo zip >\"\$d/v1.2.0.zip\" && echo \"module \$p\" >\"\$d/v1.2.0.mod\" && echo v1.2.0 >\"\$d/list\"
done
mkdir -p \"\$GOMODCACHE/cache/vcs/0a1b\" && echo \"[http] extraheader = \$GIT_CONFIG_VALUE_0\" >\"\$GOMODCACHE/cache/vcs/0a1b/config\"
[ ! -e '$stub/go-leaks' ] || echo \"\$GIT_CONFIG_VALUE_0\" >\"\$GOMODCACHE/cache/download/github.com/birdtable/corelib/@v/v1.2.0.info\""
  stub_cmd curl "printf '%s\n' \"\$*\" >>'$stub/calls'; cat >>'$stub/stdin'; cat '$stub/code'"
}
fetch() { # $@ NAME=value over the defaults
  rm -rf "$work/modcache" "$work/copy"
  run go-lib/release-modules.sh STEP=fetch 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable VISIBILITY=private "TOKEN=$tok" \
    MODCACHE=modcache OUT=copy GITHUB_API_URL=https://api.github.com "$@"
}
revoked() { # $1 how many revocations: each a DELETE of installation/token, its header on stdin alone
  local n
  n=$(grep -c -- '--config - -X DELETE .*https://api.github.com/installation/token' "$stub/calls" 2>/dev/null)
  [ "${n:-0}" = "$1" ] || fail "curl: want $1 revocation, got ${n:-0}: $(tr '\n' '|' <"$stub/calls" 2>/dev/null)"
  ! grep -qF "$tok" "$stub/calls" 2>/dev/null || fail "curl: the token is in its arguments"
  [ "$1" = 0 ] || grep -qxF "header = \"Authorization: Bearer $tok\"" "$stub/stdin" || fail "curl: the header is not on its stdin"
}
check() {
  stubs
  fetch
  want_exit 0
  want_says 'modules: fetched corelib of birdtable, revoked the token, and copied 2 module zips'
  grep -qxF 'GOPRIVATE=github.com/birdtable/corelib' "$stub/go-env" || fail "go: GOPRIVATE is not the listed repository alone: $(tr '\n' '|' <"$stub/go-env")"
  for want in KEY_0=http.https://github.com/birdtable/.extraheader "VALUE_0=Authorization: Basic $basic" COUNT=1; do
    grep -qxF "$want" "$stub/go-env" ||
      fail "go: git's extraheader is not the token's for the organization alone, no $want: $(tr '\n' '|' <"$stub/go-env")"
  done
  grep -qxF 'ARGS=mod download' "$stub/go-env" || fail "go: its arguments are not 'mod download': $(tr '\n' '|' <"$stub/go-env")"
  revoked 1
  [ -f "$work/copy/github.com/birdtable/corelib/@v/v1.2.0.zip" ] && [ -f "$work/copy/github.com/birdtable/corelib/ui/@v/v1.2.0.zip" ] ||
    fail "the copy lacks corelib or corelib/ui: $(cd "$work" && find copy -type f | tr '\n' ' ')"
  [ ! -e "$work/copy/github.com/golang" ] && [ -z "$(find "$work/copy" -name vcs)" ] ||
    fail "the copy holds more than the listed repository: $(cd "$work" && find copy -type d | tr '\n' ' ')"
  ! grep -rqF -e "$tok" -e "$basic" "$work/copy" || fail "the copy holds the token"
  want_not_says "$tok"
  want_not_says "$basic"
  [ ! -s "$out_dir/output" ] || fail "fetch wrote GITHUB_OUTPUT: $(cat "$out_dir/output")"

  # A repository that is not private: refused before go runs, and the minted token is revoked.
  for v in public internal ''; do
    stubs
    fetch "VISIBILITY=$v"
    want_exit 1
    want_says "private-modules is set, but the repository is '$v', not private"
    [ ! -e "$stub/go-env" ] || fail "go ran in a repository that is '$v'"
    revoked 1
  done

  # No secret passed: the token step mints nothing, and fetch refuses before go or curl runs.
  stubs
  fetch TOKEN=
  want_exit 1
  want_says 'the app token is empty: the modules-app-id and modules-app-key secrets mint it'
  [ ! -e "$stub/go-env" ] && [ ! -e "$stub/calls" ] || fail "go or curl ran with no token"

  # A refusal before the download revokes.
  stubs
  mkdir -p "$work/full" && : >"$work/full/x"
  run go-lib/release-modules.sh STEP=fetch 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable VISIBILITY=private "TOKEN=$tok" \
    MODCACHE=full OUT=copy GITHUB_API_URL=https://api.github.com
  want_exit 1
  want_says 'MODCACHE is not an empty folder'
  revoked 1

  # A TERM while go runs (a cancel, or the job's timeout) revokes, and does not wait for go.
  stubs
  touch "$stub/go-term"
  start=$SECONDS
  fetch
  want_exit 1
  revoked 1
  [ $((SECONDS - start)) -lt 4 ] || fail "a TERM waited for go to end"

  # GitHub refuses the revocation: red, and the exit tries once more.
  stubs
  echo 401 >"$stub/code"
  fetch
  want_exit 1
  want_says "the app token was not revoked: GitHub answered '401' and not 204"
  revoked 2

  # A failed download still revokes, and its message holds no token.
  stubs
  touch "$stub/go-fails"
  fetch
  want_exit 1
  want_says 'go mod download failed'
  want_not_says "$tok"
  want_not_says "$basic"
  revoked 1

  stubs
  touch "$stub/go-leaks"
  fetch
  want_exit 1
  want_says 'the copy of the modules holds the app token: nothing is uploaded'

  stubs
  fetch 'PRIVATE_MODULES=["corelib", "Nest"]'
  want_exit 0
  [ -f "$work/copy/github.com/birdtable/!nest/@v/v1.2.0.zip" ] || fail "Nest is not copied as !nest: $(cd "$work" && find copy -type d | tr '\n' ' ')"

  stubs
  stub_cmd go "exit 0"
  fetch
  want_exit 1
  want_says 'private-modules names corelib, but go.mod requires no module of github.com/birdtable/corelib'
  revoked 1

  # use
  stub_cmd go "[ \"\$*\" = 'env GOMODCACHE' ] && echo '$work/gomod'"
  rm -rf "$work/copy" "$work/gomod" && mkdir -p "$work/copy/github.com/birdtable/corelib/@v" && echo zip >"$work/copy/github.com/birdtable/corelib/@v/v1.2.0.zip"
  : >"$work/env"
  run go-lib/release-modules.sh STEP=use 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable "MODULES=$work/copy" "GITHUB_ENV=$work/env"
  want_exit 0
  [ "$(cat "$work/env")" = "GOPRIVATE=github.com/birdtable/corelib
GONOPROXY=github.com/birdtable/corelib
GONOSUMDB=github.com/birdtable/corelib" ] || fail "GITHUB_ENV: got '$(tr '\n' '|' <"$work/env")'"
  [ -f "$work/gomod/cache/download/github.com/birdtable/corelib/@v/v1.2.0.zip" ] ||
    fail "the copy is not in the module cache: $(cd "$work" && find gomod -type f 2>/dev/null | tr '\n' ' ')"

  run go-lib/release-modules.sh STEP=use 'PRIVATE_MODULES=["corelib", "uilib"]' OWNER=birdtable "MODULES=$work/copy" "GITHUB_ENV=$work/env"
  want_exit 1
  want_says 'the copy of the modules lacks uilib'

  # check, go-lib.yml's step before its token: each name judged, nothing fetched, no token asked for.
  run go-lib/release-modules.sh STEP=check 'PRIVATE_MODULES=["corelib", "Nest.ui_2"]' OWNER=birdtable
  want_exit 0
  want_says 'modules: private-modules corelib Nest.ui_2 of birdtable, each a repository name'
  for bad in '["corelib,uilib"]' '[".."]' '["a/b"]'; do
    run go-lib/release-modules.sh STEP=check "PRIVATE_MODULES=$bad" OWNER=birdtable
    want_exit 1
    want_says ", which is not a repository name"
  done
  run go-lib/release-modules.sh STEP=check 'PRIVATE_MODULES=[]' OWNER=birdtable
  want_exit 1
  want_says 'modules: private-modules names no repository'
}
break_file=go-lib/release-modules.sh
break_from='[ "$code" = 204 ] ||'
break_to='[ "$code" = 204 ] || true ||'
