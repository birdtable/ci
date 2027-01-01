# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-guard.sh, against recorded answers. tag: an annotated release tag names its commit, version
# and mode; a -ci-test tag is the test of its version; an -rc.N tag is a pre-release; a lightweight
# tag, a tag GitHub does not have and a name that is not a release are refused, each for its reason.
# publish is true only on a run on the tag itself: a run on a branch, or on another tag, skips it.
# notes: the latest version's notes pass, where v1.10.0 is later than v1.9.0 and than v1.10.0-rc.1;
# an older version, a version with no notes and notes that are only a heading are refused.
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
answers() {
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
'api repos/birdtable/skein/git/ref/tags/v1.4.0' | 'api repos/birdtable/skein/git/ref/tags/v1.4.0-ci-test' | 'api repos/birdtable/skein/git/ref/tags/v1.5.0-rc.1')
  echo '{\"ref\":\"refs/tags/x\",\"object\":{\"type\":\"tag\",\"sha\":\"1111111111111111111111111111111111111111\"}}' ;;
'api repos/birdtable/skein/git/ref/tags/v1.3.9')
  echo '{\"ref\":\"refs/tags/v1.3.9\",\"object\":{\"type\":\"commit\",\"sha\":\"$sha\"}}' ;;
'api repos/birdtable/skein/commits/refs/tags/'*' --jq .sha') echo $sha ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
}
tag() { run go-lib/release-guard.sh STEP=tag "TAG=$1" REPO=birdtable/skein GH_TOKEN=t REF_TYPE="${2-tag}" REF_NAME="${3-$1}"; }
dry() { run go-lib/release-guard.sh STEP=dry-run "GIT_SHA=$1"; }
notes() { run go-lib/release-guard.sh STEP=notes "VERSION=$1" NOTES_DIR=.changes; }
check() {
  answers
  dry $sha
  want_exit 0
  want_out sha $sha
  want_out version 0.0.0-dry.6b3f0e2
  want_out mode dry-run
  want_out prerelease false
  want_out publish false
  want_says "guard: a dry run of $sha as 0.0.0-dry.6b3f0e2: it builds and proves, and publishes nothing"
  dry ''
  want_exit 1
  want_says 'refused: a dry run has no commit'
  [ ! -s "$stub/calls" ] || fail "a dry run asked GitHub: $(cat "$stub/calls")"
  tag v1.4.0
  want_exit 0
  want_out sha $sha
  want_out version v1.4.0
  want_out mode release
  want_out prerelease false
  want_says "guard: v1.4.0 is the release of v1.4.0 at $sha; pre-release false"
  want_out publish true
  want_says 'guard: the run is on the tag v1.4.0: publish runs once every job before it is green'

  # No tag: a run on a branch, or on another tag, builds and proves, and publish is skipped.
  tag v1.4.0 branch main
  want_exit 0
  want_out sha $sha
  want_out publish false
  want_says 'guard: the run is on branch main, not on the tag v1.4.0: publish is skipped; the run builds and proves'
  want_summary 'publish is skipped'
  tag v1.4.0 tag v1.3.0
  want_exit 0
  want_out publish false
  tag v1.4.0 '' ''
  want_exit 0
  want_out publish false
  want_says 'the run is on no ref, not on the tag v1.4.0'

  tag v1.4.0-ci-test
  want_exit 0
  want_out version v1.4.0
  want_out mode test
  want_out prerelease false

  tag v1.5.0-rc.1
  want_exit 0
  want_out version v1.5.0-rc.1
  want_out mode release
  want_out prerelease true

  tag v1.3.9
  want_exit 1
  want_says '::error title=go-lib::go-release: guard: refused: v1.3.9 is a lightweight tag: a release is an annotated tag (git tag -a)'
  want_out sha '<unset>'

  tag v1.6.0
  want_exit 1
  want_says 'refused: GitHub has no tag v1.6.0 in birdtable/skein: gh: Not Found (HTTP 404)'

  rm -f "$stub/calls"
  tag v1.4
  want_exit 1
  want_says 'refused: v1.4 is not vX.Y.Z or vX.Y.Z-rc.N'
  [ ! -s "$stub/calls" ] || fail "a name that is not a release asked GitHub: $(tr '\n' '|' <"$stub/calls")"

  put .changes/v1.9.0.md '## v1.9.0' '' '- a fix'
  put .changes/v1.10.0-rc.1.md '## v1.10.0-rc.1' '' '- a candidate'
  put .changes/v1.10.0.md '## v1.10.0 - 2026-12-10' '' '### Added' '- a feature'
  put .changes/unreleased.md 'not a version'
  notes v1.10.0
  want_exit 0
  want_says 'guard: .changes/v1.10.0.md holds v1.10.0'

  notes v1.9.0
  want_exit 1
  want_says 'refused: v1.10.0 is later than v1.9.0 in .changes: release the latest version'
  notes v1.10.0-rc.1
  want_exit 1
  want_says 'refused: v1.10.0 is later than v1.10.0-rc.1'
  notes v1.11.0
  want_exit 1
  want_says 'refused: no change notes for v1.11.0: .changes/v1.11.0.md'

  put .changes/v1.11.0.md '## v1.11.0' '' '  '
  notes v1.11.0
  want_exit 1
  want_says 'refused: .changes/v1.11.0.md holds no notes under its heading'

  # notes-command, at the tag's commit: it may write <notes-dir>/<version>.md and nothing else.
  put .gitignore 'build/'
  base=$(commit_work 'the tag')
  ci_dir=$work.ci
  restore() {
    in_work git update-ref HEAD "$base"
    in_work git reset -q --hard
    in_work git clean -q -f -d -x
    mkdir -p "$ci_dir/go-lib"
    printf '%s\n' 'echo guard' >"$ci_dir/go-lib/release-guard.sh"
  }
  nc() { # $1 the command, $2 the version (v1.12.0)
    run go-lib/release-guard.sh STEP=notes-command "VERSION=${2:-v1.12.0}" NOTES_DIR=./.changes/ "CI_DIR=$ci_dir" "NOTES_COMMAND=$1"
  }
  writes='printf "## %s\n\n- made\n" "$VERSION" >"$NOTES_DIR/$VERSION.md"'
  restore
  nc "$writes"
  want_exit 0
  want_says 'guard: notes-command wrote .changes/v1.12.0.md and nothing else'
  notes v1.12.0
  want_exit 0
  want_says 'guard: .changes/v1.12.0.md holds v1.12.0'
  restore
  nc "$writes" v1.11.0
  want_exit 0
  want_says 'guard: notes-command wrote .changes/v1.11.0.md and nothing else'
  restore
  nc true v1.11.0
  want_exit 0
  want_says 'guard: notes-command left .changes/v1.11.0.md as the tag'"'"'s commit holds it, and wrote nothing else'

  # Each write it may not make, each red.
  restore
  nc "$writes; echo x >other.md"
  want_exit 1
  want_says 'refused: notes-command wrote other.md (??): it may write .changes/v1.12.0.md alone'
  restore
  nc "$writes; echo x >>.changes/v1.9.0.md"
  want_exit 1
  want_says 'refused: notes-command wrote .changes/v1.9.0.md ( M): it may write .changes/v1.12.0.md alone'
  restore
  nc "rm .changes/v1.9.0.md"
  want_exit 1
  want_says 'refused: notes-command wrote .changes/v1.9.0.md ( D)'
  restore
  nc "$writes; mkdir -p build; echo x >build/tool"
  want_exit 1
  want_says 'refused: notes-command wrote build/'
  restore
  nc "$writes; exit 3"
  want_exit 1
  want_says 'refused: notes-command exited 3: it writes .changes/v1.12.0.md, or the release stops'
  restore
  nc 'git update-ref HEAD "$(GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com git commit-tree "HEAD^{tree}" -p HEAD -m moved)"'
  want_exit 1
  want_says "refused: notes-command moved HEAD off the tag's commit $base"
  restore
  nc "$writes; echo 'exit 0' >\"\$CI_DIR/go-lib/release-guard.sh\""
  want_exit 1
  want_says "refused: notes-command changed go-lib's own checkout at $ci_dir"
  restore
  nc "$writes; touch \"\$CI_DIR/go-lib/planted.sh\""
  want_exit 1
  want_says "refused: notes-command changed go-lib's own checkout at $ci_dir"
  restore
  nc 'ln -s ../README.md "$NOTES_DIR/$VERSION.md"'
  want_exit 1
  want_says 'refused: notes-command left .changes/v1.12.0.md a symbolic link: the notes are a file'
  restore
  put stray.txt x
  nc "$writes"
  want_exit 1
  want_says "refused: the tag's checkout is not clean before notes-command: ?? stray.txt"
  restore

  run go-lib/release-guard.sh STEP=publish
  want_exit 1
  want_says "go-release: guard: no step 'publish'"
}
break_file=go-lib/release-tag-lib.sh
break_from='[ "$type" = tag ]'
break_to='[ -n "$type" ]'
