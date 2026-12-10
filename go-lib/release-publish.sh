#!/usr/bin/env bash
# release-publish: go-release.yml's publish job, the one job whose token writes, in three steps,
# named by $1 or STEP. Its page: docs/go-release.md.
#
#   hold     before anything is written: the tag still names the commit verdict proved, no release
#            of the tag exists yet, the artifact holds the assets check staged (by name, and each
#            held to the checksums file) and notes, and the mode and pre-release are ones guard gives.
#   create   gh release create, at the tag (--verify-tag: it never makes a tag), titled the tag,
#            with the notes: a draft for a test tag, a pre-release for vX.Y.Z-rc.N.
#            Out: url.
#   read     asks GitHub for every release of the tag: one, titled the tag, a draft only for a test
#            tag, a pre-release only for a candidate, its notes the staged notes, its assets the
#            staged assets by name, each uploaded, and the tag still at the commit verdict proved.
#            Any other answer is red: publishing passing is not the release being right.
#
# In (environment): TAG, REPO, GH_TOKEN, SHA (the commit verdict proved), MODE and PRERELEASE
# (guard's), STAGE (check's artifact: assets/ and notes.md), ASSETS (check's JSON list of the files
# under assets/), CHECKSUMS.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release: publish: $*"; }

sum256() { # $1 file -> its sha256
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# tagsha prints the commit GitHub names for the tag now, or refuses.
tagsha() {
  local s
  s=$(gh api "repos/$REPO/commits/refs/tags/$TAG" --jq .sha 2>&1) || refuse "GitHub names no commit for $TAG: $s"
  [ "$s" = "$SHA" ] || refuse "$TAG is at $s, not $SHA, the commit verdict proved: the tag moved"
}

# releases sets have to every release of the tag, drafts with them (the token writes, so it sees
# them), as one JSON list.
releases() {
  local all
  all=$(gh api --paginate "repos/$REPO/releases" 2>&1) || refuse "GitHub lists no releases of $REPO: $all"
  have=$(jq -s -c --arg t "$TAG" 'add // [] | map(select(.tag_name == $t))' <<<"$all" 2>/dev/null) ||
    refuse "GitHub's list of releases is not JSON: $all"
}

want_draft() { if [ "$MODE" = test ]; then echo true; else echo false; fi; }

step=${1:-${STEP:-}}
case $step in
hold)
  case $MODE in release | test) ;; *) refuse "mode is '$MODE', not release or test" ;; esac
  case $PRERELEASE in true | false) ;; *) refuse "pre-release is '$PRERELEASE', not true or false" ;; esac
  [[ $SHA =~ ^[0-9a-f]{40}$ ]] || refuse "no commit from verdict: '$SHA'"
  tagsha
  releases
  [ "$(jq length <<<"$have")" = 0 ] || refuse "a release of $TAG already exists: delete it to publish $TAG again"
  [ -s "$STAGE/notes.md" ] || refuse "the artifact holds no notes for $TAG"
  [ -f "$STAGE/assets/$CHECKSUMS" ] || refuse "the artifact holds no $CHECKSUMS"
  got=$(cd "$STAGE/assets" && find . -type f | sed 's|^\./||' | sort | jq -R . | jq -s -c .)
  want=$(jq -c 'sort' <<<"$ASSETS" 2>/dev/null) || refuse "check's assets is not a JSON list: '$ASSETS'"
  [ "$got" = "$want" ] || refuse "the artifact holds $got, not the $want check staged"
  while IFS= read -r line || [ -n "$line" ]; do
    [[ $line =~ ^([0-9a-f]{64})\ [\ *](.+)$ ]] || continue
    n=${BASH_REMATCH[2]}
    [ -f "$STAGE/assets/$n" ] || continue
    [ "$(sum256 "$STAGE/assets/$n")" = "${BASH_REMATCH[1]}" ] || refuse "$n does not hold to $CHECKSUMS"
  done <"$STAGE/assets/$CHECKSUMS"
  echo "publish: $TAG at $SHA, $(jq length <<<"$want") assets held to $CHECKSUMS; no release of $TAG yet"
  ;;
create)
  flags=(--repo "$REPO" --verify-tag --title "$TAG" --notes-file "$STAGE/notes.md")
  [ "$(want_draft)" = false ] || flags+=(--draft)
  [ "$PRERELEASE" = false ] || flags+=(--prerelease)
  files=()
  for f in "$STAGE"/assets/*; do files+=("$f"); done
  url=$(gh release create "$TAG" "${flags[@]}" "${files[@]}" 2>&1) || refuse "gh release create $TAG failed: $url"
  out url "$url"
  echo "publish: $TAG created, ${#files[@]} assets: $url"
  ;;
read)
  releases
  n=$(jq length <<<"$have")
  [ "$n" = 1 ] || refuse "GitHub has $n releases of $TAG, not 1"
  rel=$(jq -c '.[0]' <<<"$have")
  [ "$(jq -r '.name' <<<"$rel")" = "$TAG" ] || refuse "the release of $TAG is titled '$(jq -r '.name' <<<"$rel")', not $TAG"
  draft=$(jq -r '.draft' <<<"$rel")
  [ "$draft" = "$(want_draft)" ] || refuse "the release of $TAG has draft $draft, not $(want_draft) for a $MODE tag"
  pre=$(jq -r '.prerelease' <<<"$rel")
  [ "$pre" = "$PRERELEASE" ] || refuse "the release of $TAG has pre-release $pre, not $PRERELEASE"
  [ "$(jq -r '.body // ""' <<<"$rel" | tr -d '\r')" = "$(cat "$STAGE/notes.md")" ] ||
    refuse "the release of $TAG does not hold the notes check staged"
  names=$(jq -c '[.assets[].name] | sort' <<<"$rel")
  want=$(jq -c 'sort' <<<"$ASSETS")
  [ "$names" = "$want" ] || refuse "the release of $TAG holds $names, not the $want check staged"
  left=$(jq -r '[.assets[] | select(.state != "uploaded") | .name] | join(", ")' <<<"$rel")
  [ -z "$left" ] || refuse "the release of $TAG holds assets not uploaded: $left"
  tagsha
  echo "publish: GitHub has the release of $TAG: draft $draft, pre-release $pre, $(jq length <<<"$want") assets, at $SHA"
  summary "publish: $TAG released at $SHA: draft $draft, pre-release $pre, $(jq length <<<"$want") assets"
  ;;
*)
  red "go-release: publish: no step '$step': hold, create or read"
  ;;
esac
