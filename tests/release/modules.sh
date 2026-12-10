# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-modules.sh, with go and curl stubbed. fetch: go mod download sees the token in its git url
# rewrite alone, for the caller's organization, and GOPRIVATE names the listed repositories alone;
# the token is revoked (DELETE /installation/token) whether the download passed or not, and red unless
# GitHub answers 204; only the listed repositories' download folders are copied, never cache/vcs;
# nothing is written to GITHUB_OUTPUT or GITHUB_ENV, and the token is in no log line and no copied
# file. A copy that holds the token, a listed repository go.mod does not require, a failed download
# and an empty token (no secret passed) are refused. A name with an upper-case letter is spelt as
# the module cache spells it. use: the copy first in GOPROXY and the repositories out of the checksum
# database, through GITHUB_ENV; a copy that lacks a repository is refused.
tok=ghs_0123456789abcdefTOKEN
stubs() { # go: makes the modules GOPRIVATE names; curl: answers $stub/code (204 by default)
  mkdir -p "$stub"
  rm -f "$stub/go-env" "$stub/calls" "$stub/go-fails" "$stub/go-leaks"
  echo 204 >"$stub/code"
  stub_cmd go "printf 'GOPRIVATE=%s\nKEY_0=%s\nVALUE_0=%s\nCOUNT=%s\n' \"\$GOPRIVATE\" \"\$GIT_CONFIG_KEY_0\" \"\$GIT_CONFIG_VALUE_0\" \"\$GIT_CONFIG_COUNT\" >'$stub/go-env'
[ ! -e '$stub/go-fails' ] || { echo \"go: github.com/birdtable/corelib: git ls-remote \$GIT_CONFIG_KEY_0: exit status 128\"; exit 1; }
IFS=, read -ra ps <<<\"\$GOPRIVATE\"
for p in \"\${ps[@]}\" github.com/birdtable/corelib/ui github.com/golang/text; do
  e=\$(printf '%s' \"\$p\" | sed 's/[A-Z]/!&/g' | tr 'A-Z' 'a-z')
  d=\$GOMODCACHE/cache/download/\$e/@v
  mkdir -p \"\$d\" && echo zip >\"\$d/v1.2.0.zip\" && echo \"module \$p\" >\"\$d/v1.2.0.mod\" && echo v1.2.0 >\"\$d/list\"
done
mkdir -p \"\$GOMODCACHE/cache/vcs/0a1b\" && echo \"[remote] url = \$GIT_CONFIG_KEY_0\" >\"\$GOMODCACHE/cache/vcs/0a1b/config\"
[ ! -e '$stub/go-leaks' ] || echo \"\$GIT_CONFIG_KEY_0\" >\"\$GOMODCACHE/cache/download/github.com/birdtable/corelib/@v/v1.2.0.info\""
  stub_cmd curl "printf '%s\n' \"\$*\" >>'$stub/calls'; cat '$stub/code'"
}
fetch() { # $@ NAME=value over the defaults
  rm -rf "$work/modcache" "$work/copy"
  run go-lib/release-modules.sh STEP=fetch 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable "TOKEN=$tok" \
    MODCACHE=modcache OUT=copy GITHUB_API_URL=https://api.github.com "$@"
}
check() {
  stubs
  fetch
  want_exit 0
  want_says 'modules: fetched corelib of birdtable, revoked the token, and copied 2 module zips'
  grep -qxF 'GOPRIVATE=github.com/birdtable/corelib' "$stub/go-env" || fail "go: GOPRIVATE is not the listed repository alone: $(tr '\n' '|' <"$stub/go-env")"
  grep -qxF "KEY_0=url.https://x-access-token:${tok}@github.com/birdtable/.insteadOf" "$stub/go-env" &&
    grep -qxF 'VALUE_0=https://github.com/birdtable/' "$stub/go-env" && grep -qxF 'COUNT=1' "$stub/go-env" ||
    fail "go: the url rewrite is not the token's for the organization alone: $(tr '\n' '|' <"$stub/go-env")"
  grep -qF -- "-X DELETE -H Authorization: Bearer $tok" "$stub/calls" && grep -qF 'https://api.github.com/installation/token' "$stub/calls" ||
    fail "curl: the token is not revoked: $(tr '\n' '|' <"$stub/calls" 2>/dev/null)"
  [ -f "$work/copy/github.com/birdtable/corelib/@v/v1.2.0.zip" ] && [ -f "$work/copy/github.com/birdtable/corelib/ui/@v/v1.2.0.zip" ] ||
    fail "the copy lacks corelib or corelib/ui: $(cd "$work" && find copy -type f | tr '\n' ' ')"
  [ ! -e "$work/copy/github.com/golang" ] && [ -z "$(find "$work/copy" -name vcs)" ] ||
    fail "the copy holds more than the listed repository: $(cd "$work" && find copy -type d | tr '\n' ' ')"
  ! grep -rqF "$tok" "$work/copy" || fail "the copy holds the token"
  want_not_says "$tok"
  [ ! -s "$out_dir/output" ] || fail "fetch wrote GITHUB_OUTPUT: $(cat "$out_dir/output")"

  # No secret passed: the token step mints nothing, and fetch refuses before go or curl runs.
  stubs
  fetch TOKEN=
  want_exit 1
  want_says 'the app token is empty: the modules-app-id and modules-app-key secrets mint it'
  [ ! -e "$stub/go-env" ] && [ ! -e "$stub/calls" ] || fail "go or curl ran with no token"

  stubs
  echo 401 >"$stub/code"
  fetch
  want_exit 1
  want_says "the app token was not revoked: GitHub answered '401' and not 204"

  # A failed download still revokes, and its message holds no token.
  stubs
  touch "$stub/go-fails"
  fetch
  want_exit 1
  want_says 'go mod download failed'
  want_not_says "$tok"
  grep -qF 'installation/token' "$stub/calls" 2>/dev/null || fail "a failed download left the token unrevoked"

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

  # use
  rm -rf "$work/copy" && mkdir -p "$work/copy/github.com/birdtable/corelib/@v"
  : >"$work/env"
  run go-lib/release-modules.sh STEP=use 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable "MODULES=$work/copy" "GITHUB_ENV=$work/env"
  want_exit 0
  [ "$(cat "$work/env")" = "GOPROXY=file://$work/copy,https://proxy.golang.org,direct
GONOSUMDB=github.com/birdtable/corelib" ] || fail "GITHUB_ENV: got '$(tr '\n' '|' <"$work/env")'"

  run go-lib/release-modules.sh STEP=use 'PRIVATE_MODULES=["corelib", "uilib"]' OWNER=birdtable "MODULES=$work/copy" "GITHUB_ENV=$work/env"
  want_exit 1
  want_says 'the copy of the modules lacks uilib'
}
break_file=go-lib/release-modules.sh
break_from='[ "$code" = 204 ] ||'
break_to='[ "$code" = 204 ] || true ||'
