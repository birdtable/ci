# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh one: an artifact that has the digest its own job gave is unpacked in TO, as
# download-artifact unpacks it (its names, its bytes, no mode kept). One with another digest is red, and
# nothing of it is unpacked. Each artifact read by its name is held this way: the private modules, both
# builds, the notes and check's release.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
one() { # $1 the artifact, $2 its digest, $3 the folder it is in
  hold one "NAME=$1" "DIGEST=$2" "FROM=$3"
}
a_build() { # $1 the text of the archive: build's files, in work/files
  rm -rf "$work/files"
  put files/a_linux_amd64.tar.gz "$1"
  printf '%s  %s\n' "$(sum_of "$work/files/a_linux_amd64.tar.gz")" a_linux_amd64.tar.gz >"$work/files/checksums.txt"
}
check() {
  local built rebuilt name
  # The names, the bytes and the modes: a file its job could not write to comes out writable, not executable.
  fresh
  rm -rf "$work/files"
  put files/a_linux_amd64.tar.gz 'the archive'
  put 'files/sub/.a name with spaces' 'hidden'
  chmod 555 "$work/files/a_linux_amd64.tar.gz"
  zipped down/release-build.zip files
  one release-build "$digest" down
  want_exit 0
  want_says "artifacts: release-build has the digest its job gave, $digest"
  want_file held/a_linux_amd64.tar.gz 'the archive'
  want_file 'held/sub/.a name with spaces' 'hidden'
  if [ ! -w "$work/held/a_linux_amd64.tar.gz" ] || [ -x "$work/held/a_linux_amd64.tar.gz" ]; then fail "the archive's mode was kept"; fi

  # The digest is the zip's own whatever its folder is called: sha256sum marks a line whose path has a backslash.
  fresh
  zipped 'down\a/release-build.zip' files
  one release-build "$digest" 'down\a'
  want_exit 0
  want_file held/a_linux_amd64.tar.gz 'the archive'

  # release-build with another digest than build gave.
  fresh
  a_build 'the archive'
  zipped down/built/artifact.zip files
  built=$digest
  a_build 'another archive'
  zipped down/built/artifact.zip files
  one release-build "$built" down/built
  want_exit 1
  want_says "::error title=go-lib::go-release: artifacts: release-build: the zip downloaded has the digest $digest, not $built, which its job gave; if one job was run again by itself, run the whole release again"
  want_none

  # Both builds with another digest than their jobs gave: each is held to its own.
  fresh
  a_build 'the archive'
  zipped down/built/artifact.zip files
  built=$digest
  rm "$work/files/a_linux_amd64.tar.gz"
  zipped down/rebuilt/artifact.zip files
  rebuilt=$digest
  a_build 'another archive'
  zipped down/built/artifact.zip files
  rm "$work/files/a_linux_amd64.tar.gz"
  zipped down/rebuilt/artifact.zip files
  one release-build "$built" down/built
  want_exit 1
  want_says "release-build: the zip downloaded has the digest"
  one release-rebuild "$rebuilt" down/rebuilt
  want_exit 1
  want_says "release-rebuild: the zip downloaded has the digest"
  want_none

  # Each of the others read by name.
  for name in release-modules release-notes release-v1.4.0 release-dry-run; do
    fresh
    artifact down "$name" file.md 'its text'
    built=$digest
    one "$name" "$built" down
    want_exit 0
    want_file held/file.md 'its text'
    fresh
    artifact down "$name" file.md 'another text'
    one "$name" "$built" down
    want_exit 1
    want_says "$name: the zip downloaded has the digest $digest, not $built"
    want_none
  done

  # TO holds files already, as the repository's notes folder does: they stay.
  fresh
  put held/v1.3.0.md 'before'
  artifact down release-notes v1.4.0.md 'its text'
  one release-notes "$digest" down
  want_exit 0
  want_file held/v1.3.0.md 'before'
  want_file held/v1.4.0.md 'its text'
}
break_file=go-lib/release-artifacts.sh
break_from='[ "$got" = "$3" ] ||'
break_to='[ -n "$got" ] ||'
