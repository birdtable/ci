# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-digest.sh: record holds an install leg's one digest line, and compare holds the runners
# install-digest names to one digest. A leg that wrote no line, two lines or a line out of form is
# red at record, naming its runner; at compare, a runner that left no digest, and two runners whose
# digests differ, are red, naming both.
A=sha256:1111111111111111111111111111111111111111111111111111111111111111
B=sha256:2222222222222222222222222222222222222222222222222222222222222222
record() { # $@ NAME=value
  run go-lib/release-digest.sh STEP=record OS=macos-latest DIGEST_FILE=digest.txt "$@"
}
compare() { # $@ NAME=value
  run go-lib/release-digest.sh STEP=compare 'INSTALL_DIGEST=["ubuntu-latest","macos-latest"]' DIGESTS=digests "$@"
}
check() {
  put digest.txt "$A"
  record
  want_exit 0
  want_says "install digest: macos-latest installed $A"
  want_summary "install digest: macos-latest installed \`$A\`"

  # A Windows leg's line ends in a carriage return; a blank line around it is not a second line.
  printf '\n%s\r\n\n' "$A" >"$work/digest.txt"
  record
  want_exit 0
  want_says "macos-latest installed $A"

  rm -f "$work/digest.txt"
  record
  want_exit 1
  want_says 'go-release: install digest: macos-latest: install-command wrote no digest file to $DIGEST_FILE'
  put digest.txt "$A" "$B"
  record
  want_exit 1
  want_says 'macos-latest: install-command wrote 2 lines, not one'
  put digest.txt
  record
  want_exit 1
  want_says 'macos-latest: install-command wrote 0 lines, not one'
  put digest.txt 'sha256: 11'
  record
  want_exit 1
  want_says "macos-latest: install-command wrote 'sha256: 11', not 1 to 200 characters"
  record 'OS=macos latest'
  want_exit 1
  want_says "the leg's runner 'macos latest' is not a runner label"

  put digests/install-digest-ubuntu-latest/install-digest.txt "$A"
  put digests/install-digest-macos-latest/install-digest.txt "$A"
  compare
  want_exit 0
  want_says "install digest: ubuntu-latest, macos-latest each installed $A"
  want_summary "| macos-latest | \`$A\` |"

  put digests/install-digest-macos-latest/install-digest.txt "$B"
  compare
  want_exit 1
  want_says "go-release: install digest: macos-latest installed $B, and ubuntu-latest installed $A: the runners do not install the same release"

  rm -rf "$work/digests/install-digest-macos-latest"
  compare
  want_exit 1
  want_says 'install digest: macos-latest: the leg wrote no digest file'

  compare 'INSTALL_DIGEST=["ubuntu-latest"]'
  want_exit 1
  want_says "install-digest '[\"ubuntu-latest\"]' is not a list of two runners or more"

  run go-lib/release-digest.sh
  want_exit 1
  want_says "release-digest.sh takes record or compare, not ''"
}
break_file=go-lib/release-digest.sh
break_from='elif [ "$d" != "$first" ]; then'
break_to='elif [ "$d" = "-" ]; then'
