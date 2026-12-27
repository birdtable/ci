# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The macOS chain starts with deps' darwin leg, so the scan waits for no other macOS job, and
# cache-write-macos waits for it, run or not.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-nightly.yml" PROFILE=go-nightly
  want_exit 0
}
break_file=.github/workflows/go-nightly.yml
break_from='    needs: [changes, deps-leg-macos]'
break_to='    needs: changes'
