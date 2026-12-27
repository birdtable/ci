# shellcheck shell=bash disable=SC2034,SC2154
# The two builds of the release-check.sh cases, the engines beside them, and the run of the script.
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
engines() { # both passes of each target, the same
  local t
  rm -rf "$work/engines"
  for t in windows_amd64 linux_amd64; do
    put "engines/engine-build-$t/engine" "$t engine"
    put "engines/engine-rebuild-$t/engine" "$t engine"
  done
}
notes() { put .changes/v1.4.0.md '## v1.4.0 - 2026-12-10' '' '### Added' '' '- go-release.yml'; }
# Guard's matrix: each target built twice, and windows_amd64 built once.
twice='[{"pass":"build","target":"windows_amd64","slot":1},{"pass":"rebuild","target":"windows_amd64","slot":2},{"pass":"build","target":"linux_amd64","slot":3},{"pass":"rebuild","target":"linux_amd64","slot":4}]'
windows_once='[{"pass":"build","target":"windows_amd64","once":true,"slot":1},{"pass":"build","target":"linux_amd64","slot":3},{"pass":"rebuild","target":"linux_amd64","slot":4}]'
stage() { # $@ NAME=value
  run go-lib/release-check.sh BUILT=built REBUILT=rebuilt CHECKSUMS=checksums.txt "ASSETS=*.tar.gz
*.deb
*.rpm" NOTES_DIR=.changes VERSION=v1.4.0 TAG=v1.4.0 STAGE=stage "ROWS=$twice" "$@"
}
