#!/usr/bin/env bash
# release-modules: the private modules of go-release.yml, for a repository whose go.mod requires
# modules of its organization's private repositories. Its page: docs/go-release.md, "Private modules".
#
#   fetch  in the modules job, after the app token is minted: go mod download, with the token in
#          the environment of that one command (a git url rewrite, never git config or GITHUB_ENV);
#          then the token is revoked, and red unless GitHub answers 204; then each listed
#          repository's modules are copied out of the module cache's download folder, the form a
#          GOPROXY file:// URL serves, and the copy is red if it holds the token.
#   use    in each job that builds: the copy is the first GOPROXY, and the listed repositories are
#          left out of the checksum database, through GITHUB_ENV. No token is read.
#
# In (environment): STEP; PRIVATE_MODULES (a JSON list of repository names); OWNER (the
# organization). fetch: TOKEN, MODCACHE (a new or empty folder for the module cache), OUT (the folder
# the copy goes in), GITHUB_API_URL. use: MODULES (the folder the copy was downloaded to).
# Out: one line saying what it did; exit 1 on what it refuses.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "modules: $*"; }

[[ ${OWNER:-} =~ ^[A-Za-z0-9-]+$ ]] || refuse "the organization '${OWNER:-}' is not a GitHub owner name"
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and test("^[A-Za-z0-9_.-]+$") and (test("^\\.+$") | not))
  and (length == (unique | length))' >/dev/null 2>&1 <<<"${PRIVATE_MODULES:-}" ||
  refuse "private-modules is not a JSON list of repository names, each once"
repos=()
while IFS= read -r r; do repos+=("$r"); done < <(jq -r '.[]' <<<"$PRIVATE_MODULES")
paths=$(printf "github.com/$OWNER/%s," "${repos[@]}")
paths=${paths%,}
# The module cache and a GOPROXY spell an upper-case letter as ! and the letter in lower case.
esc() { printf "%s" "$1" | sed "s/[A-Z]/!&/g" | tr "A-Z" "a-z"; }
owner=$(esc "$OWNER")

case ${STEP:-} in
fetch)
  [ -n "${TOKEN:-}" ] || refuse "the app token is empty: the modules-app-id and modules-app-key secrets mint it"
  [ -n "${MODCACHE:-}" ] && mkdir -p "$MODCACHE" && [ -z "$(ls -A "$MODCACHE")" ] || refuse "MODCACHE is not an empty folder"
  [ -n "${OUT:-}" ] || refuse "OUT names no folder"
  got=$(env GOMODCACHE="$MODCACHE" GOPRIVATE="$paths" GOFLAGS=-mod=readonly GOWORK=off \
    GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0="url.https://x-access-token:${TOKEN}@github.com/$OWNER/.insteadOf" \
    GIT_CONFIG_VALUE_0="https://github.com/$OWNER/" \
    go mod download 2>&1)
  status=$?
  code=$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE \
    -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' \
    "${GITHUB_API_URL:-https://api.github.com}/installation/token" 2>/dev/null)
  [ "$status" -eq 0 ] || refuse "go mod download failed, so the modules could not be fetched (is the app installed on ${repos[*]}, with contents: read?): ${got//"$TOKEN"/***}"
  [ "$code" = 204 ] || refuse "the app token was not revoked: GitHub answered '$code' and not 204"
  for r in "${repos[@]}"; do
    from="$MODCACHE/cache/download/github.com/$owner/$(esc "$r")"
    [ -d "$from" ] || refuse "private-modules names $r, but go.mod requires no module of github.com/$OWNER/$r"
    mkdir -p "$OUT/github.com/$owner"
    cp -R "$from" "$OUT/github.com/$owner/$(esc "$r")" || refuse "the modules of $r could not be copied"
  done
  # The copy is served as a GOPROXY: it holds zips, go.mod files and version lists, no git remote.
  if grep -rlF -e "$TOKEN" "$OUT" >/dev/null 2>&1; then
    refuse "the copy of the modules holds the app token: nothing is uploaded"
  fi
  echo "modules: fetched ${repos[*]} of $OWNER, revoked the token, and copied $(find "$OUT" -name '*.zip' | wc -l | tr -d ' ') module zips"
  ;;
use)
  [ -d "${MODULES:-}" ] || refuse "the copy of the modules is not at '${MODULES:-}': the modules job uploads it"
  for r in "${repos[@]}"; do
    [ -d "$MODULES/github.com/$owner/$(esc "$r")" ] || refuse "the copy of the modules lacks $r"
  done
  p=${MODULES//\\//}
  if [[ $p == /* ]]; then url="file://$p"; else url="file:///$p"; fi
  {
    echo "GOPROXY=$url,https://proxy.golang.org,direct"
    echo "GONOSUMDB=$paths"
  } >>"${GITHUB_ENV:-/dev/stdout}"
  echo "modules: ${repos[*]} of $OWNER from the modules job's copy, first in GOPROXY"
  ;;
*) refuse "no step '${STEP:-}': fetch or use" ;;
esac
