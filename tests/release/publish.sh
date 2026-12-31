# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh, against recorded answers. hold: the commit verdict proved on main with its
# .changes/<v>.md, the tag at it, no release of it yet and the staged assets held to the checksums
# file pass; a commit off main, no .changes file, a moved tag, a release that exists, an asset missing
# or changed, a mode guard never gives and no notes are refused. create: gh release create at the
# tag, always a draft, a pre-release only for a candidate. read: the draft GitHub has is the one
# asked for; each mismatch read back (no release, its title, not a draft, pre-release, notes, assets,
# an asset not uploaded, a tag moved after) is red, and nothing is made public. public: a release
# tag's draft, read back again and the tag checked, made public by its id and read back not a draft;
# a test tag's stays a draft; a tag moved first is red with nothing made public, and a release still
# a draft after is red. A re-run: hold and create take this run's own unfinished draft, upload only
# what it lacks and refuse every other release.
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
moved=7777777777777777777777777777777777777777
assets='["checksums.txt","skein_1.4.0_amd64.deb","skein_1.4.0_linux_amd64.tar.gz"]'
sum256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi; }
staged() { # check's artifact: two assets, the checksums file, the notes
  rm -rf "$work/stage"
  put stage/assets/skein_1.4.0_linux_amd64.tar.gz 'linux archive'
  put stage/assets/skein_1.4.0_amd64.deb 'deb package'
  local f
  for f in skein_1.4.0_amd64.deb skein_1.4.0_linux_amd64.tar.gz; do
    printf '%s  %s\n' "$(sum256 "$work/stage/assets/$f")" "$f"
  done >"$work/stage/assets/checksums.txt"
  put stage/notes.md '### Added' '' '- go-release.yml'
}
mainsha=0123456789abcdef0123456789abcdef01234567
answers() { # $1 the tag's commit, $2 the releases GitHub lists, $3 the commit against main (behind)
  mkdir -p "$stub"
  printf '%s\n' "$1" >"$stub/tagsha"
  printf '%s\n' "$2" >"$stub/releases"
  printf '{"status": "%s", "behind_by": 2}\n' "${3:-behind}" >"$stub/compare"
  printf '{"ref": "refs/heads/main", "object": {"type": "commit", "sha": "%s"}}\n' "$mainsha" >"$stub/main"
  echo file >"$stub/notes"
  rm -f "$stub/calls" "$stub/create-fails" "$stub/upload-fails" "$stub/patch-fails" "$stub/patch-noop"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
'api repos/birdtable/skein/commits/refs/tags/v1.4.0 --jq .sha') cat '$stub/tagsha' ;;
'api --paginate repos/birdtable/skein/releases') cat '$stub/releases' ;;
'api repos/birdtable/skein/git/ref/heads/main') cat '$stub/main' ;;
'api repos/birdtable/skein/compare/$mainsha...$sha') cat '$stub/compare' ;;
'api repos/birdtable/skein/contents/.changes/v1.4.0.md?ref=$sha --jq .type')
  [ -s '$stub/notes' ] || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; }
  cat '$stub/notes' ;;
'release create v1.4.0 '*)
  [ ! -e '$stub/create-fails' ] || { echo 'HTTP 422: Validation Failed' >&2; exit 1; }
  echo https://github.com/birdtable/skein/releases/tag/untagged-1 ;;
'release upload v1.4.0 '*)
  [ ! -e '$stub/upload-fails' ] || { echo 'HTTP 422: Validation Failed' >&2; exit 1; } ;;
'api -X PATCH repos/birdtable/skein/releases/42 -F draft=false')
  [ ! -e '$stub/patch-fails' ] || { echo 'HTTP 422: Validation Failed' >&2; exit 1; }
  [ -e '$stub/patch-noop' ] || { jq -c '.[0].draft = false | .[0].html_url = \"https://github.com/birdtable/skein/releases/tag/v1.4.0\"' '$stub/releases' >'$stub/releases.new' && mv '$stub/releases.new' '$stub/releases'; }
  echo '{}' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
}
release() { # $1 tag, $2 draft, $3 prerelease, $4 title, $5... asset names: one release, as GitHub lists it
  jq -n -c --arg t "$1" --argjson d "$2" --argjson p "$3" --arg n "$4" --rawfile b "$work/stage/notes.md" \
    '[{id: 42, html_url: "https://github.com/birdtable/skein/releases/tag/untagged-1", tag_name: $t, name: $n, draft: $d, prerelease: $p, body: $b, assets: ($ARGS.positional | map({name: ., state: "uploaded"}))}]' \
    --args "${@:5}"
}
all3() { echo checksums.txt skein_1.4.0_amd64.deb skein_1.4.0_linux_amd64.tar.gz; }
draft() { # this run's own draft with the assets named, each uploaded with the staged file's digest
  local n d='{}'
  for n in "$@"; do d=$(jq -c --arg n "$n" --arg d "sha256:$(sum256 "$work/stage/assets/$n")" '.[$n] = $d' <<<"$d"); done
  release v1.4.0 true false v1.4.0 "$@" | jq -c --argjson d "$d" '.[0].assets |= map(.digest = $d[.name])'
}
pub() { # $1 step, $2... NAME=value over the defaults
  run go-lib/release-publish.sh "STEP=$1" TAG=v1.4.0 REPO=birdtable/skein GH_TOKEN=t "SHA=$sha" VERSION=v1.4.0 \
    MODE=release PRERELEASE=false ATTEST=false STAGE=stage "ASSETS=$assets" CHECKSUMS=checksums.txt NOTES_DIR=.changes "${@:2}"
}
check() {
  # hold
  staged
  answers "$sha" '[]'
  pub hold
  want_exit 0
  want_says "publish: v1.4.0 at $sha, 3 assets held to checksums.txt; no release of v1.4.0 yet"

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.3.0 false false v1.3.0 $(all3))"
  pub hold
  want_exit 0

  # A tag off main: validate-sha's check, run again here, refuses it before anything is written.
  answers "$sha" '[]' ahead
  pub hold
  want_exit 1
  want_says "::error title=validate-sha::$sha is not on main (ahead)"
  want_says "go-release: publish: v1.4.0 is at $sha, which is not on main: nothing is published off main"
  grep -q '^release create' "$stub/calls" && fail 'a tag off main reached gh release create'

  answers "$sha" '[]' diverged
  pub hold
  want_exit 1
  want_says 'which is not on main'

  answers "$sha" '[]'
  : >"$stub/notes"
  pub hold
  want_exit 1
  want_says "no change notes for v1.4.0: GitHub has no .changes/v1.4.0.md at $sha"

  answers "$sha" '[]'
  echo dir >"$stub/notes"
  pub hold
  want_exit 1
  want_says "no change notes for v1.4.0: .changes/v1.4.0.md at $sha is a dir, not a file"

  # notes-command's notes: guard wrote them at the commit, and check's artifact carries them, so no
  # file of the commit is asked for.
  answers "$sha" '[]'
  : >"$stub/notes"
  pub hold NOTES_MADE=true
  want_exit 0
  want_says "publish: the notes for v1.4.0 are notes-command's, written by guard at $sha and carried by check's artifact"
  if grep -q contents/ "$stub/calls"; then fail "notes-command's notes asked GitHub for a file of the commit"; fi
  pub hold NOTES_MADE=yes
  want_exit 1
  want_says "go-release: publish: notes-made is 'yes', not true or false"

  answers "$moved" '[]'
  pub hold
  want_exit 1
  want_says "::error title=go-lib::go-release: publish: v1.4.0 is at $moved, not $sha, the commit verdict proved: the tag moved"

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 false false v1.4.0 $(all3))"
  pub hold
  want_exit 1
  want_says 'a release of v1.4.0 already exists: delete it to publish v1.4.0 again'

  answers "$sha" '[]'
  rm "$work/stage/assets/skein_1.4.0_amd64.deb"
  pub hold
  want_exit 1
  want_says 'the artifact holds ["checksums.txt","skein_1.4.0_linux_amd64.tar.gz"], not the ["checksums.txt","skein_1.4.0_amd64.deb","skein_1.4.0_linux_amd64.tar.gz"] check staged'

  staged
  put stage/assets/skein_1.4.0_amd64.deb 'another deb'
  pub hold
  want_exit 1
  want_says 'skein_1.4.0_amd64.deb does not hold to checksums.txt'

  staged
  pub hold MODE=draft
  want_exit 1
  want_says "mode is 'draft', not release or test"

  put stage/notes.md
  pub hold
  want_exit 1
  want_says 'the artifact holds no notes for v1.4.0'

  # A re-run finds the draft its cut first attempt left: hold lets it through, and create uploads
  # only what it lacks, one that never finished included, and makes no second release.
  staged
  answers "$sha" "$(draft checksums.txt skein_1.4.0_amd64.deb | jq -c '.[0].assets += [{name: "skein_1.4.0_linux_amd64.tar.gz", state: "starter"}]')"
  pub hold
  want_exit 0
  want_says "an earlier attempt's unfinished draft of v1.4.0 is there, to be finished"
  pub create
  want_exit 0
  want_says 'publish: v1.4.0, the unfinished draft finished, 1 assets uploaded'
  grep -qxF 'release upload v1.4.0 --repo birdtable/skein --clobber stage/assets/skein_1.4.0_linux_amd64.tar.gz' "$stub/calls" ||
    fail "a partial draft: gh was asked: $(tr '\n' '|' <"$stub/calls")"
  grep -q '^release create' "$stub/calls" && fail 'a second release was created'

  answers "$sha" "$(draft checksums.txt)"
  : >"$stub/upload-fails"
  pub create
  want_exit 1
  want_says 'gh release upload v1.4.0 failed: HTTP 422: Validation Failed'

  # Cut after the last upload: nothing is left to upload.
  # shellcheck disable=SC2046
  answers "$sha" "$(draft $(all3))"
  pub create
  want_exit 0
  want_says '0 assets uploaded'
  grep -q '^release upload' "$stub/calls" && fail 'a whole draft was uploaded to'

  # Every other release is refused, by hold and by create, with nothing written.
  # shellcheck disable=SC2046
  whole=$(draft $(all3))
  for edit in \
    '.[0].draft = false|already exists: delete it' \
    '.[0].published_at = "2026-01-02T03:04:05Z"|already exists: delete it' \
    '.[0].name = "other"|a draft with another title' \
    '.[0].prerelease = true|a draft with another pre-release flag' \
    '.[0].body = "other notes"|a draft with other notes' \
    '.[0].assets += [{name: "extra.zip", state: "uploaded"}]|a draft with extra.zip, which check did not stage' \
    '.[0].assets[1].digest = "sha256:0"|a draft whose skein_1.4.0_amd64.deb is not the staged file' \
    '.[0].assets[1].digest = null|(digest none)' \
    '. + .|more than one'; do
    answers "$sha" "$(jq -c "${edit%|*}" <<<"$whole")"
    for s in hold create; do
      pub "$s"
      want_exit 1
      want_says "${edit##*|}"
    done
    grep -qE '^release (create|upload)' "$stub/calls" && fail "${edit%|*}: something was written"
  done

  answers "$moved" "$whole"
  pub create
  want_exit 1
  want_says 'the tag moved'

  # create: always a draft
  staged
  answers "$sha" '[]'
  pub create
  want_exit 0
  want_says 'publish: v1.4.0 created as a draft, 3 assets'
  grep -qxF 'release create v1.4.0 --repo birdtable/skein --verify-tag --title v1.4.0 --notes-file stage/notes.md --draft stage/assets/checksums.txt stage/assets/skein_1.4.0_amd64.deb stage/assets/skein_1.4.0_linux_amd64.tar.gz' "$stub/calls" ||
    fail "a release: gh was asked: $(tr '\n' '|' <"$stub/calls")"

  answers "$sha" '[]'
  pub create MODE=test
  want_exit 0
  grep -qF -- '--notes-file stage/notes.md --draft stage/assets/' "$stub/calls" || fail "a test tag is not a draft: $(tr '\n' '|' <"$stub/calls")"

  answers "$sha" '[]'
  pub create PRERELEASE=true
  want_exit 0
  grep -qF -- '--notes-file stage/notes.md --draft --prerelease stage/assets/' "$stub/calls" || fail "a candidate is not a pre-release: $(tr '\n' '|' <"$stub/calls")"

  answers "$sha" '[]'
  : >"$stub/create-fails"
  pub create
  want_exit 1
  want_says 'gh release create v1.4.0 failed: HTTP 422: Validation Failed'

  # read: the draft, for a release tag and a test tag alike
  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub read
  want_exit 0
  want_says "publish: GitHub has the release of v1.4.0: draft true, pre-release false, 3 assets, at $sha"

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub read MODE=test
  want_exit 0

  # The read-back mismatches, each red, and none makes anything public.
  answers "$sha" '[]'
  pub read
  want_exit 1
  want_says 'GitHub has 0 releases of v1.4.0, not 1'

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false 'v1.4.0 (draft)' $(all3))"
  pub read
  want_exit 1
  want_says "the release of v1.4.0 is titled 'v1.4.0 (draft)', not v1.4.0"

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 false false v1.4.0 $(all3))"
  pub read
  want_exit 1
  want_says 'the release of v1.4.0 has draft false, not true'

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true true v1.4.0 $(all3))"
  pub read
  want_exit 1
  want_says 'the release of v1.4.0 has pre-release true, not false'

  answers "$sha" "$(release v1.4.0 true false v1.4.0 checksums.txt skein_1.4.0_amd64.deb)"
  pub read
  want_exit 1
  want_says 'the release of v1.4.0 holds ["checksums.txt","skein_1.4.0_amd64.deb"], not the'

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3) | jq -c '.[0].assets[1].state = "starter"')"
  pub read
  want_exit 1
  want_says 'the release of v1.4.0 holds assets not uploaded: skein_1.4.0_amd64.deb'

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3) | jq -c '.[0].body = "other notes"')"
  pub read
  want_exit 1
  want_says 'the release of v1.4.0 does not hold the notes check staged'

  # shellcheck disable=SC2046
  answers "$moved" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub read
  want_exit 1
  want_says "v1.4.0 is at $moved, not $sha"
  grep -q 'PATCH' "$stub/calls" && fail 'read made a release public'

  # public: a release tag's draft made public by its id, and read back
  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub public
  want_exit 0
  grep -qxF 'api -X PATCH repos/birdtable/skein/releases/42 -F draft=false' "$stub/calls" ||
    fail "public: gh was asked: $(tr '\n' '|' <"$stub/calls")"
  want_says "publish: GitHub has the release of v1.4.0: draft false, pre-release false, 3 assets, at $sha"
  want_out url https://github.com/birdtable/skein/releases/tag/v1.4.0
  want_summary "publish: v1.4.0 released at $sha"

  # A test tag's stays a draft: nothing is made public.
  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub public MODE=test
  want_exit 0
  want_says 'publish: v1.4.0 is a test tag: its release stays a draft'
  want_summary 'publish: v1.4.0, a test tag, released as a draft'
  grep -q 'PATCH' "$stub/calls" && fail 'a test tag was made public'

  # The tag moved after read: red, and nothing made public.
  # shellcheck disable=SC2046
  answers "$moved" "$(release v1.4.0 true false v1.4.0 $(all3))"
  pub public
  want_exit 1
  want_says "v1.4.0 is at $moved, not $sha"
  want_out url '<unset>'
  grep -q 'PATCH' "$stub/calls" && fail 'a moved tag was made public'

  # GitHub took the edit, and the release is still a draft: red.
  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  : >"$stub/patch-noop"
  pub public
  want_exit 1
  want_says 'the release of v1.4.0 has draft true, not false'
  want_out url '<unset>'

  # shellcheck disable=SC2046
  answers "$sha" "$(release v1.4.0 true false v1.4.0 $(all3))"
  : >"$stub/patch-fails"
  pub public
  want_exit 1
  want_says 'making the release of v1.4.0 public failed: HTTP 422: Validation Failed'

  run go-lib/release-publish.sh STEP=tag
  want_exit 1
  want_says "go-release: publish: no step 'tag': hold, create, read or public"
}
break_file=go-lib/release-publish.sh
break_from='[ "$draft" = "$want_draft" ]'
break_to='[ "$draft" = "$draft" ]'
