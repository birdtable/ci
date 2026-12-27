# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: a row the matrix declares built once needs no rebuild, and the log and the summary name it,
# and claim no second build of it. A rebuild of it that is there all the same is red. With no such row neither
# speaks of one.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  notes
  builds
  engines
  rm -rf "$work/engines/engine-rebuild-windows_amd64"
  stage ENGINES=engines "ROWS=$windows_once"
  want_exit 0
  want_out asset-count 4
  want_summary 'check: engine windows_amd64: built once; the nightly dry run builds it twice'
  want_summary 'check: the two builds of v1.4.0 are the same, but say nothing of engine windows_amd64, built once; 4 assets: checksums.txt'
  want_no_summary 'linux_amd64: built once'
  want_says 'check: engine windows_amd64: built once; the nightly dry run builds it twice'
  want_says 'check: the two builds of v1.4.0 are the same, but say nothing of engine windows_amd64, built once; 4 assets staged'

  engines
  stage ENGINES=engines "ROWS=$windows_once"
  want_exit 1
  want_says 'check: engine windows_amd64: said to be built once, but there is a rebuild of it'

  stage ENGINES=engines
  want_exit 0
  want_summary 'check: the two builds of v1.4.0 are the same; 4 assets: checksums.txt'
  want_no_summary 'built once'
  want_not_says 'built once'
}
break_file=go-lib/release-check.sh
break_from='  summary "check: engine $t: built once; the nightly dry run builds it twice"'
break_to='  :'
