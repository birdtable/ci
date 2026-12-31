#!/usr/bin/env bash
# release-publish: go-release.yml's publish job, the one job whose token writes, in three steps,
# named by $1 or STEP. Its page: docs/go-release.md.
#
#   hold     before anything is written: the commit verdict proved is on main (validate-sha's own
#            check, asked of GitHub), <notes-dir>/<version>.md is a file at it (unless notes-command
#            wrote it: then guard wrote it at that commit, and check's artifact carries it), the tag
#            still names that commit, the artifact
#            holds the assets check staged (by name, and each held to the checksums file) and notes,
#            the mode and pre-release are ones guard gives, each file is signed where a signature was
#            asked for (signed_by), and no release of the tag exists, but for this run's own unfinished
#            draft (own_draft).
#   create   gh release create, at the tag (--verify-tag: it never makes a tag), titled the tag,
#            with the notes, always as a draft, which no one but the repository's writers sees; a
#            pre-release for vX.Y.Z-rc.N. Where an earlier attempt left its unfinished draft, only
#            what that draft lacks is uploaded into it (gh release upload).
#   read     asks GitHub for every release of the tag: one, titled the tag, a draft, a pre-release
#            only for a candidate, its notes the staged notes, its assets the staged assets by name,
#            each uploaded, and the tag still at the commit verdict proved. Any other answer is red,
#            and the release stays a draft: a wrong release is never public.
#   public   a release tag's draft read back again, the tag checked last, then made public by its
#            id (draft=false), then read back as read does, now not a draft. A test tag's
#            release stays a draft. Out: url, the release's page.
#
# In (environment): TAG, REPO, GH_TOKEN, SHA (the commit verdict proved), VERSION, MODE and
# PRERELEASE (guard's), NOTES_DIR, NOTES_MADE (true when the caller's notes-command wrote the notes in
# guard), STAGE (check's artifact: assets/ and notes.md), ASSETS (check's JSON list of the files
# under assets/), CHECKSUMS; ATTEST (true or false: the caller asked for a signature) and BUNDLE (the
# attestation file sign made); hold alone: SIGNER (the one workflow whose signature counts,
# <owner>/<repository>/.github/workflows/<file>) and SIGNER_SHA (the commit it ran at).
#
# With ATTEST true, a release's tag (MODE release) needs BUNDLE in every step, whatever the job's if:
# says, and the release holds it under one name, attestation.json. A test tag's draft is not signed.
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

# asked reads ATTEST: sets signed (true when this release must hold a signature) and WANTED, the JSON
# list of the files the release is to hold. Refuses a signature asked for and not there.
bundle_name=attestation.json
asked() {
  signed=false WANTED=$ASSETS
  case ${ATTEST:-} in
  true) [ "$MODE" != release ] || signed=true ;;
  false) ;;
  *) refuse "attest is '${ATTEST:-}', not true or false" ;;
  esac
  [ "$signed" = true ] || return 0
  [ -f "${BUNDLE:-}" ] && [ -s "$BUNDLE" ] ||
    refuse "attest asked for a signature on $TAG's files and there is none: nothing is published unsigned"
  WANTED=$(jq -c --arg n "$bundle_name" 'if type == "array" and index($n) == null then . + [$n] else error("no") end' <<<"$ASSETS" 2>/dev/null) ||
    refuse "check's assets is not a JSON list of names without $bundle_name, the signature's own: '$ASSETS'"
}

# staged prints where file $1 of the release is on this runner.
staged() {
  if [ "$signed" = true ] && [ "$1" = "$bundle_name" ]; then printf '%s' "$BUNDLE"; else printf '%s' "$STAGE/assets/$1"; fi
}

# signed_by refuses file $1 of the stage unless BUNDLE holds a signature of these bytes, made on a
# GitHub-hosted runner by the workflow SIGNER at SIGNER_SHA, for this repository at this tag and SHA.
# gh checks the signature and each of those. Some versions of gh take --signer-workflow as the start
# of the signer's name, so the name in the certificate is compared here too, whole: SIGNER, an @, and a
# ref or a commit, and nothing else.
signed_by() {
  local got err
  err=$(mktemp) || refuse "no temporary file"
  got=$(gh attestation verify "$STAGE/assets/$1" --bundle "$BUNDLE" --repo "$REPO" \
    --signer-workflow "$SIGNER" --signer-digest "$SIGNER_SHA" \
    --source-ref "refs/tags/$TAG" --source-digest "$SHA" \
    --deny-self-hosted-runners --format json 2>"$err" </dev/null) ||
    refuse "$1 is not signed by $SIGNER at $SIGNER_SHA for $REPO, $TAG at $SHA: $(tr '\n' ' ' <"$err" | cut -c1-600)"
  rm -f "$err"
  jq -e --arg s "https://github.com/$SIGNER@" 'type == "array" and length > 0
    and all(.[]; .verificationResult.signature.certificate.subjectAlternativeName
      | type == "string" and startswith($s) and (.[($s | length):] | test("\\A(refs/[^@\\s]+|[0-9a-f]{40})\\z")))' \
    >/dev/null 2>&1 <<<"$got" ||
    refuse "$1 is signed by $(jq -c '[.[].verificationResult.signature.certificate.subjectAlternativeName]' <<<"$got" 2>/dev/null || echo 'no one gh names'), not by $SIGNER"
}

# releases sets have to every release of the tag, drafts with them (the token writes, so it sees
# them), as one JSON list.
releases() {
  local all
  all=$(gh api --paginate "repos/$REPO/releases" 2>&1) || refuse "GitHub lists no releases of $REPO: $all"
  have=$(jq -s -c --arg t "$TAG" 'add // [] | map(select(.tag_name == $t))' <<<"$all" 2>/dev/null) ||
    refuse "GitHub's list of releases is not JSON: $all"
}

# release_is $1 (true or false): GitHub has one release of the tag, as check staged it, with draft $1,
# and the tag still names the commit verdict proved; else refused. Sets rel.
release_is() {
  local want_draft=$1 n draft pre names want left
  releases
  n=$(jq length <<<"$have")
  [ "$n" = 1 ] || refuse "GitHub has $n releases of $TAG, not 1"
  rel=$(jq -c '.[0]' <<<"$have")
  [ "$(jq -r '.name' <<<"$rel")" = "$TAG" ] || refuse "the release of $TAG is titled '$(jq -r '.name' <<<"$rel")', not $TAG"
  draft=$(jq -r '.draft' <<<"$rel")
  [ "$draft" = "$want_draft" ] || refuse "the release of $TAG has draft $draft, not $want_draft"
  pre=$(jq -r '.prerelease' <<<"$rel")
  [ "$pre" = "$PRERELEASE" ] || refuse "the release of $TAG has pre-release $pre, not $PRERELEASE"
  [ "$(jq -r '.body // ""' <<<"$rel" | tr -d '\r')" = "$(cat "$STAGE/notes.md")" ] ||
    refuse "the release of $TAG does not hold the notes check staged"
  names=$(jq -c '[.assets[].name] | sort' <<<"$rel")
  want=$(jq -c 'sort' <<<"$WANTED")
  [ "$names" = "$want" ] || refuse "the release of $TAG holds $names, not the $want check staged"
  left=$(jq -r '[.assets[] | select(.state != "uploaded") | .name] | join(", ")' <<<"$rel")
  [ -z "$left" ] || refuse "the release of $TAG holds assets not uploaded: $left"
  tagsha
  echo "publish: GitHub has the release of $TAG: draft $draft, pre-release $pre, $(jq length <<<"$want") assets, at $SHA"
}

# existing refuses a release of the tag that a re-run may not finish; $1 says why.
existing() { refuse "a release of $TAG already exists$1: delete it to publish $TAG again"; }

# own_draft: the releases of the tag (have, not empty) are one draft that an earlier attempt to
# publish what check staged left unfinished: never public, its title, pre-release and notes the
# staged ones, every asset it lists a staged one, and every uploaded one with the staged file's
# content, by GitHub's digest. The caller has checked that the tag is still at SHA. Else refused.
# The signature alone may differ: a second attempt signs anew, and its bytes are never the first's. The
# one this run checked then replaces it. Sets missing, the files the draft does not hold uploaded.
own_draft() {
  local rel n state digest listed stale=
  [ "$(jq length <<<"$have")" = 1 ] || existing ", more than one"
  rel=$(jq -c '.[0]' <<<"$have")
  [ "$(jq -r '.draft == true and .published_at == null' <<<"$rel")" = true ] || existing ""
  [ "$(jq -r '.name' <<<"$rel")" = "$TAG" ] || existing ", a draft with another title"
  [ "$(jq -r '.prerelease' <<<"$rel")" = "$PRERELEASE" ] || existing ", a draft with another pre-release flag"
  [ "$(jq -r '.body // ""' <<<"$rel" | tr -d '\r')" = "$(cat "$STAGE/notes.md")" ] ||
    existing ", a draft with other notes"
  listed=$(jq -r '.assets[] | [.name, .state, .digest // "none"] | @tsv' <<<"$rel")
  while IFS=$'\t' read -r n state digest; do
    [ -n "$n" ] || continue
    jq -e --arg n "$n" 'index($n) != null' <<<"$WANTED" >/dev/null || existing ", a draft with $n, which check did not stage"
    [ "$state" = uploaded ] || continue
    [ "$digest" != "sha256:$(sum256 "$(staged "$n")")" ] || continue
    if [ "$signed" = true ] && [ "$n" = "$bundle_name" ]; then
      stale=$n
      continue
    fi
    existing ", a draft whose $n is not the staged file (digest $digest)"
  done <<<"$listed"
  missing=$(jq -r --argjson want "$WANTED" --arg stale "$stale" \
    '$want - [.assets[] | select(.state == "uploaded" and .name != $stale) | .name] | .[]' <<<"$rel")
}

step=${1:-${STEP:-}}
case $step in hold | create | read | public) asked ;; esac
case $step in
hold)
  case $MODE in release | test) ;; *) refuse "mode is '$MODE', not release or test" ;; esac
  case $PRERELEASE in true | false) ;; *) refuse "pre-release is '$PRERELEASE', not true or false" ;; esac
  [[ $SHA =~ ^[0-9a-f]{40}$ ]] || refuse "no commit from verdict: '$SHA'"
  # On main, by validate-sha's own check of GitHub's main and compare, run here again: what writes
  # does not lean on a job before it alone.
  SHA=$SHA ON_MAIN=true REPO=$REPO bash "$(dirname "${BASH_SOURCE[0]}")/../actions/validate-sha/run.sh" before ||
    refuse "$TAG is at $SHA, which is not on main: nothing is published off main"
  notes="$NOTES_DIR/$VERSION.md"
  case ${NOTES_MADE:-false} in
  true)
    # notes-command wrote them in guard, at this commit, and guard held them to the notes check:
    # they are no file of the commit, and the artifact's notes.md is them.
    echo "publish: the notes for $VERSION are notes-command's, written by guard at $SHA and carried by check's artifact"
    ;;
  false)
    kind=$(gh api "repos/$REPO/contents/$notes?ref=$SHA" --jq .type 2>&1) ||
      refuse "no change notes for $VERSION: GitHub has no $notes at $SHA: $kind"
    [ "$kind" = file ] || refuse "no change notes for $VERSION: $notes at $SHA is a $kind, not a file"
    ;;
  *) refuse "notes-made is '$NOTES_MADE', not true or false" ;;
  esac
  tagsha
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
  held="publish: $TAG at $SHA, $(jq length <<<"$want") assets held to $CHECKSUMS"
  if [ "$signed" = true ]; then
    [[ ${SIGNER:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/\.github/workflows/[A-Za-z0-9_.-]+$ ]] || refuse "no workflow to hold the signature to: '${SIGNER:-}'"
    [[ ${SIGNER_SHA:-} =~ ^[0-9a-f]{40}$ ]] || refuse "no commit to hold the signature's workflow to: '${SIGNER_SHA:-}'"
    while IFS= read -r n; do signed_by "$n"; done < <(jq -r '.[]' <<<"$want")
    held="$held, each signed by $SIGNER at $SIGNER_SHA"
  fi
  releases
  if [ "$(jq length <<<"$have")" = 0 ]; then
    echo "$held; no release of $TAG yet"
  else
    own_draft
    echo "$held; an earlier attempt's unfinished draft of $TAG is there, to be finished"
  fi
  ;;
create)
  releases
  if [ "$(jq length <<<"$have")" != 0 ]; then
    tagsha
    own_draft
    files=()
    while IFS= read -r n; do
      [ -z "$n" ] || files+=("$(staged "$n")")
    done <<<"$missing"
    if [ "${#files[@]}" != 0 ]; then
      # --clobber replaces an asset of these names that never finished uploading, and an earlier attempt's
      # signature.
      got=$(gh release upload "$TAG" --repo "$REPO" --clobber "${files[@]}" 2>&1) || refuse "gh release upload $TAG failed: $got"
    fi
    echo "publish: $TAG, the unfinished draft finished, ${#files[@]} assets uploaded"
    exit 0
  fi
  flags=(--repo "$REPO" --verify-tag --title "$TAG" --notes-file "$STAGE/notes.md" --draft)
  [ "$PRERELEASE" = false ] || flags+=(--prerelease)
  files=()
  for f in "$STAGE"/assets/*; do files+=("$f"); done
  [ "$signed" = false ] || files+=("$BUNDLE")
  got=$(gh release create "$TAG" "${flags[@]}" "${files[@]}" 2>&1) || refuse "gh release create $TAG failed: $got"
  echo "publish: $TAG created as a draft, ${#files[@]} assets"
  ;;
read)
  release_is true
  ;;
public)
  if [ "$MODE" = test ]; then
    release_is true
    out url "$(jq -r '.html_url // ""' <<<"$rel")"
    echo "publish: $TAG is a test tag: its release stays a draft"
    summary "publish: $TAG, a test tag, released as a draft at $SHA"
    exit 0
  fi
  # The draft read back once more, the tag checked last, then made public by its id: GitHub's
  # lookup by tag name does not find a draft.
  release_is true
  id=$(jq -r '.id' <<<"$rel")
  [[ $id =~ ^[0-9]+$ ]] || refuse "GitHub's release of $TAG has no id: '$id'"
  got=$(gh api -X PATCH "repos/$REPO/releases/$id" -F draft=false 2>&1) || refuse "making the release of $TAG public failed: $got"
  release_is false
  out url "$(jq -r '.html_url // ""' <<<"$rel")"
  summary "publish: $TAG released at $SHA: pre-release $PRERELEASE, $(jq length <<<"$WANTED") assets$([ "$signed" = false ] || printf ', signed')"
  ;;
*)
  red "go-release: publish: no step '$step': hold, create, read or public"
  ;;
esac
