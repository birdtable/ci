# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a dry run takes the run's own commit, packs, publishes nothing, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local t
  answers
  for t in '' v1.4.0 v1.4.0-rc.1 v1.4.0-ci-test; do
    guard "$t" DRY_RUN=true REF_TYPE=branch REF_NAME=main
    want_exit 0
    want_out sha $sha
    want_out pack true
    want_out publish false
    want_summary 'npm-release: a dry run: it packs, and publish is skipped'
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='if [ "$DRY_RUN" = true ]; then'
break_to='if false; then'
