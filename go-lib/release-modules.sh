#!/usr/bin/env bash
# release-modules: the private modules of go-release.yml, go-release-proof.yml and go-lib.yml, for a private repository whose go.mod requires
# modules of its organization's private repositories. Its page: docs/go-release.md, "Private modules".
#
#   check  in go-lib.yml's modules job, before the app token is minted: each name of private-modules
#          (lib.sh's private_modules_refusal) and the owner, which go-release.yml's guard and
#          go-release-proof.yml's plan judge before their modules job.
#   fetch  in the modules job, after the app token is minted, and only in a private repository: the
#          modules' copy is a run artifact, and a public repository's run serves its artifacts to
#          anyone. go mod download, with the token in the environment of that one command alone (git's
#          http extraheader for the organization, through GIT_CONFIG_*, never git config, GITHUB_ENV or
#          a command's arguments); then the token is revoked, and red unless GitHub answers 204; an exit
#          on a refusal or a signal revokes it too. curl reads the token on stdin. Then each listed
#          repository's modules are copied out of the module cache's download folder, and the copy is
#          red if it holds the token.
#   use    in each job that builds: the copy is put into the job's module cache, and the listed
#          repositories are GOPRIVATE, GONOPROXY and GONOSUMDB, through GITHUB_ENV; GOPROXY stays as
#          it was. go reads those modules from the cache, held to go.sum, and a version the copy lacks
#          fails on a git fetch with no token: no proxy and no checksum database sees their paths.
#
# In (environment): STEP; PRIVATE_MODULES (a JSON list of repository names); OWNER (the
# organization). fetch: VISIBILITY (the repository's: private, internal or public), TOKEN, MODCACHE (a
# new or empty folder for the module cache), OUT (the folder the copy goes in), GITHUB_API_URL. use:
# MODULES (the folder the copy was downloaded to).
# Out: one line saying what it did; exit 1 on what it refuses.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "modules: $*"; }

[[ ${OWNER:-} =~ ^[A-Za-z0-9-]+$ ]] || refuse "the organization '${OWNER:-}' is not a GitHub owner name"
why=$(private_modules_refusal "${PRIVATE_MODULES:-}") || refuse "$why"
[ "$(jq length <<<"$PRIVATE_MODULES")" -gt 0 ] || refuse "private-modules names no repository"
repos=()
while IFS= read -r r; do repos+=("$r"); done < <(jq -r '.[]' <<<"$PRIVATE_MODULES")
paths=$(printf "github.com/$OWNER/%s," "${repos[@]}")
paths=${paths%,}
# The module cache and a GOPROXY spell an upper-case letter as ! and the letter in lower case.
esc() { printf "%s" "$1" | sed "s/[[:upper:]]/!&/g" | tr "[:upper:]" "[:lower:]"; }
owner=$(esc "$OWNER")

case ${STEP:-} in
check)
  # Before the token is minted: the checks above, which judge every name it would be minted for, and
  # nothing more.
  echo "modules: private-modules ${repos[*]} of $OWNER, each a repository name"
  ;;
fetch)
  # From here, any exit revokes a token not yet revoked: a refusal, a failed download, or a cancel.
  revoked='' pid='' log=''
  revoke() { # prints GitHub's answer; curl reads the token on stdin, never in its arguments
    curl -sS -o /dev/null -w '%{http_code}' --config - -X DELETE -H 'Accept: application/vnd.github+json' \
      "${GITHUB_API_URL:-https://api.github.com}/installation/token" 2>/dev/null \
      <<<"header = \"Authorization: Bearer $TOKEN\""
  }
  onexit() {
    [ -z "$pid" ] || kill "$pid" 2>/dev/null
    [ -z "${TOKEN:-}" ] || [ -n "$revoked" ] || revoke >/dev/null
    [ -z "$log" ] || rm -f "$log"
  }
  trap onexit EXIT
  trap 'exit 1' INT TERM HUP
  [ "${VISIBILITY:-}" = private ] ||
    refuse "private-modules is set, but the repository is '${VISIBILITY:-}', not private: the modules' copy is a run artifact, and a public repository's run serves its artifacts to anyone"
  [ -n "${TOKEN:-}" ] || refuse "the app token is empty: the modules-app-id and modules-app-key secrets mint it"
  [ -n "${MODCACHE:-}" ] && mkdir -p "$MODCACHE" && [ -z "$(ls -A "$MODCACHE")" ] || refuse "MODCACHE is not an empty folder"
  [ -n "${OUT:-}" ] || refuse "OUT names no folder"
  log=$(mktemp) || refuse "no file for go's log"
  basic=$(printf 'x-access-token:%s' "$TOKEN" | base64 | tr -d '\n')
  # In the background, so that a cancel's signal reaches the trap while go runs.
  GOMODCACHE="$MODCACHE" GOPRIVATE="$paths" GOFLAGS=-mod=readonly GOWORK=off GIT_TERMINAL_PROMPT=0 \
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.https://github.com/$OWNER/.extraheader" \
    GIT_CONFIG_VALUE_0="Authorization: Basic $basic" go mod download >"$log" 2>&1 &
  pid=$!
  wait "$pid"
  status=$?
  pid=
  got=$(cat "$log")
  got=${got//"$TOKEN"/***}
  got=${got//"$basic"/***}
  code=$(revoke)
  [ "$code" != 204 ] || revoked=1
  [ "$status" -eq 0 ] || refuse "go mod download failed, so the modules could not be fetched (is the app installed on ${repos[*]}, with contents: read?): $got"
  [ "$code" = 204 ] || refuse "the app token was not revoked: GitHub answered '$code' and not 204"
  for r in "${repos[@]}"; do
    from="$MODCACHE/cache/download/github.com/$owner/$(esc "$r")"
    [ -d "$from" ] || refuse "private-modules names $r, but go.mod requires no module of github.com/$OWNER/$r"
    mkdir -p "$OUT/github.com/$owner"
    cp -R "$from" "$OUT/github.com/$owner/$(esc "$r")" || refuse "the modules of $r could not be copied"
  done
  # The copy is the download folder's form: zips, go.mod files, .info files and version lists, no git remote.
  # The patterns come on a file descriptor, never in argv, where any process of the runner could read them.
  if grep -rlF -f <(printf '%s\n%s\n' "$TOKEN" "$basic") "$OUT" >/dev/null 2>&1; then
    refuse "the copy of the modules holds the app token: nothing is uploaded"
  fi
  echo "modules: fetched ${repos[*]} of $OWNER, revoked the token, and copied $(find "$OUT" -name '*.zip' | wc -l | tr -d ' ') module zips"
  ;;
use)
  [ -d "${MODULES:-}" ] || refuse "the copy of the modules is not at '${MODULES:-}': the modules job uploads it"
  cache=$(go env GOMODCACHE) && [ -n "$cache" ] || refuse "go env GOMODCACHE names no folder"
  for r in "${repos[@]}"; do
    from="$MODULES/github.com/$owner/$(esc "$r")"
    [ -d "$from" ] || refuse "the copy of the modules lacks $r"
    to="$cache/cache/download/github.com/$owner/$(esc "$r")"
    mkdir -p "$to" || refuse "no folder for $r in the module cache"
    cp -R "$from/." "$to/" || refuse "the modules of $r could not be put into the module cache"
  done
  for v in GOPRIVATE GONOPROXY GONOSUMDB; do echo "$v=$paths"; done >>"${GITHUB_ENV:-/dev/stdout}"
  echo "modules: ${repos[*]} of $OWNER from the modules job's copy, in the module cache; no proxy or checksum database asked for them"
  ;;
*) refuse "no step '${STEP:-}': check, fetch or use" ;;
esac
