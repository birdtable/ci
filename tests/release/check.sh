# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: two builds with the same checksums file stage the assets the globs match, the
# checksums file with them, and the notes without their heading. Two builds that differ, a file that
# does not hold to the checksums file, an asset the checksums file does not name, globs that match
# nothing and a line that is not "<sha256>  <file>" are each red, naming the fault.
sum256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi; }
builds() { # the two builds, the same
  rm -rf "$work/built" "$work/rebuilt" "$work/stage"
  put built/skein_1.4.0_linux_amd64.tar.gz 'linux archive'
  put built/skein_1.4.0_darwin_arm64.tar.gz 'darwin archive'
  put built/skein_1.4.0_amd64.deb 'deb package'
  put built/config.yaml 'goreleaser config, not an asset'
  local f
  for f in skein_1.4.0_amd64.deb skein_1.4.0_darwin_arm64.tar.gz skein_1.4.0_linux_amd64.tar.gz; do
    printf '%s  %s\n' "$(sum256 "$work/built/$f")" "$f"
  done >"$work/checksums"
  mkdir -p "$work/rebuilt"
  cp "$work/checksums" "$work/built/checksums.txt"
  cp "$work/checksums" "$work/rebuilt/checksums.txt"
}
stage() { # $@ NAME=value
  run go-lib/release-check.sh BUILT=built REBUILT=rebuilt CHECKSUMS=checksums.txt "ASSETS=*.tar.gz
*.deb
*.rpm" NOTES_DIR=.changes VERSION=v1.4.0 TAG=v1.4.0 STAGE=stage "$@"
}
check() {
  put .changes/v1.4.0.md '## v1.4.0 - 2026-12-10' '' '### Added' '' '- go-release.yml'
  builds
  stage
  want_exit 0
  want_out asset-count 4
  want_out assets '["checksums.txt","skein_1.4.0_amd64.deb","skein_1.4.0_darwin_arm64.tar.gz","skein_1.4.0_linux_amd64.tar.gz"]'
  want_says 'check: the two builds of v1.4.0 are the same; 4 assets staged with v1.4.0'
  want_summary 'check: the two builds of v1.4.0 are the same; 4 assets: checksums.txt, skein_1.4.0_amd64.deb'
  [ "$(tr '\n' '|' <"$work/stage/notes.md")" = '### Added||- go-release.yml|' ] || fail "notes.md: got '$(tr '\n' '|' <"$work/stage/notes.md")'"
  [ ! -e "$work/stage/assets/config.yaml" ] || fail "staged config.yaml, which no glob names"
  cmp -s "$work/stage/assets/checksums.txt" "$work/checksums" || fail "the staged checksums file is not build's"

  # A dry run needs no notes, and stages none.
  rm -rf "$work/.changes"
  builds
  stage DRY_RUN=true VERSION=0.0.0-dry.6b3f0e2 'TAG=the dry run'
  want_exit 0
  want_out asset-count 4
  want_says 'check: the two builds of the dry run are the same; 4 assets'
  [ ! -e "$work/stage/notes.md" ] || fail "a dry run staged notes.md"
  stage
  want_exit 1
  want_says 'no change notes for v1.4.0'
  put .changes/v1.4.0.md '## v1.4.0 - 2026-12-10' '' '### Added' '' '- go-release.yml'

  builds
  printf '%s  %s\n' 0000000000000000000000000000000000000000000000000000000000000000 skein_1.4.0_amd64.deb >"$work/rebuilt/checksums.txt"
  stage
  want_exit 1
  want_says '::error title=go-lib::go-release: check: the two builds of v1.4.0 differ: the release does not build to the same bytes'
  want_out assets '<unset>'

  builds
  rm "$work/rebuilt/checksums.txt"
  stage
  want_exit 1
  want_says 'check: rebuild made no checksums.txt'

  builds
  put built/skein_1.4.0_amd64.deb 'another deb'
  stage
  want_exit 1
  want_says 'check: skein_1.4.0_amd64.deb does not hold to checksums.txt'

  builds
  put built/skein_1.4.0_x86_64.rpm 'rpm package'
  stage
  want_exit 1
  want_says 'check: skein_1.4.0_x86_64.rpm is not named in checksums.txt'

  builds
  stage 'ASSETS=*.zip'
  want_exit 1
  want_says 'check: build made no asset that assets names'

  builds
  echo 'not a checksum line' >>"$work/built/checksums.txt"
  cp "$work/built/checksums.txt" "$work/rebuilt/checksums.txt"
  stage
  want_exit 1
  want_says "check: checksums.txt: 'not a checksum line' is not '<sha256>  <file>'"

  builds
  stage VERSION=v1.5.0
  want_exit 1
  want_says 'check: no change notes for v1.5.0: .changes/v1.5.0.md'

  # Each engine target's two passes are compared by target: the same pass is green, and the one
  # that differs is named, whatever the checksums file says.
  builds
  for t in windows_amd64 linux_amd64; do
    put "engines/engine-build-$t/engine" "$t engine"
    put "engines/engine-rebuild-$t/engine" "$t engine"
  done
  stage ENGINES=engines
  want_exit 0
  put engines/engine-rebuild-windows_amd64/engine 'windows_amd64 engine, with a timestamp'
  stage ENGINES=engines
  want_exit 1
  want_says 'the two builds of v1.4.0 differ in engine windows_amd64: that target'"'"'s engine-command does not build to the same bytes'
  want_not_says 'linux_amd64: that'

  # With the runner-image records: two passes on different runner images name both images; the
  # same image on both passes leaves the line as it is; a missing record is said, not guessed.
  put engines/engine-rebuild-linux_amd64/engine 'linux_amd64 engine, other libc.a'
  put images/runner-image-build-linux_amd64/image os=ubuntu24 version=20261207.207 \
    'container=buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18' container-id=sha256:a8de
  put images/runner-image-rebuild-linux_amd64/image os=ubuntu24 version=20261213.212 \
    'container=buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18' container-id=sha256:a8de
  put images/runner-image-build-windows_amd64/image os=win25 version=20261207.88 container=
  put images/runner-image-rebuild-windows_amd64/image os=win25 version=20261207.88 container=
  stage ENGINES=engines RUNNER_IMAGES=images
  want_exit 1
  want_says 'the two builds of v1.4.0 differ in engine linux_amd64 windows_amd64: that target'"'"'s engine-command does not build to the same bytes; linux_amd64: the runner images differ: build ran on ubuntu24 20261207.207, container buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18 (sha256:a8de), rebuild on ubuntu24 20261213.212, container buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18 (sha256:a8de)'
  want_not_says 'windows_amd64: the runner images differ'
  put images/runner-image-rebuild-linux_amd64/image os=ubuntu24 version=20261207.207 \
    'container=buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18' container-id=sha256:a8de
  put engines/engine-rebuild-windows_amd64/engine 'windows_amd64 engine'
  stage ENGINES=engines RUNNER_IMAGES=images
  want_exit 1
  want_says 'the two builds of v1.4.0 differ in engine linux_amd64: that target'"'"'s engine-command does not build to the same bytes'
  want_not_says 'runner images differ'
  want_not_says 'bytes;'
  rm -rf "$work/images/runner-image-rebuild-linux_amd64"
  stage ENGINES=engines RUNNER_IMAGES=images
  want_exit 1
  want_says 'same bytes; linux_amd64: no runner-image record for rebuild'
  # Different images whose two passes are the same bytes stay green.
  put engines/engine-rebuild-linux_amd64/engine 'linux_amd64 engine'
  put images/runner-image-rebuild-linux_amd64/image os=ubuntu24 version=20261213.212 container=
  stage ENGINES=engines RUNNER_IMAGES=images
  want_exit 0
  put engines/engine-rebuild-windows_amd64/engine 'windows_amd64 engine, with a timestamp'
  rm -rf "$work/engines/engine-rebuild-windows_amd64"
  stage ENGINES=engines
  want_exit 1
  want_says 'engine windows_amd64: rebuild left no files'
}
break_file=go-lib/release-check.sh
break_from='if ! cmp -s "$BUILT/$CHECKSUMS" "$REBUILT/$CHECKSUMS"; then'
break_to='if false; then'
