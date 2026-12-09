# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# loaded-ref.sh (SPEC section 9, tests/actions/loaded-ref), over action_path values as the runner
# records them: an action loaded @main, one whose path has an empty segment where the commit goes,
# and one loaded at a commit other than ref each stop with the reason; the matching commit passes,
# for an action in a subfolder (the path's last segment is the folder, never the commit), and on
# Windows' backslashes. An action_ref that disagrees, a ref that is not 40 hex, and a local path stop.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
other=d8329fc1cc938780ffdd9f94e0d364e0ea74f579
at() { # $1 action_path, $@ more NAME=value
  run actions/nightly-report/loaded-ref.sh NAME=nightly-report "ACTION_PATH=$1" "REF=$sha" "${@:2}"
}
check() {
  at "/home/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report"
  want_exit 0
  want_says "nightly-report: loaded at $sha, its ref"
  at "D:\\a\\_actions\\birdtable\\ci\\$sha\\actions\\nightly-report" "ACTION_REF=$sha"
  want_exit 0

  at /home/runner/work/_actions/birdtable/ci/main/actions/nightly-report
  want_exit 1
  want_says "nightly-report: refused: it was loaded at 'main', not a 40-hex commit"
  at /home/runner/work/_actions/birdtable/ci//actions/nightly-report
  want_exit 1
  want_says 'nightly-report: refused: its path names no commit after _actions/<owner>/<repo>/'
  at "/home/runner/work/_actions/birdtable/ci/$other/actions/nightly-report"
  want_exit 1
  want_says "nightly-report: refused: it was loaded at $other but ref is $sha"
  at "/home/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report" ACTION_REF=main
  want_exit 1
  want_says "nightly-report: refused: it was loaded at $sha but github.action_ref is 'main'"
  at "/home/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report" REF=main
  want_exit 1
  want_says "nightly-report: refused: ref is 'main', not a 40-hex commit"
  at /home/runner/work/ci/ci/actions/nightly-report
  want_exit 1
  want_says 'nightly-report: refused: it was not loaded from a uses: line at a commit'
}
break_file=actions/nightly-report/loaded-ref.sh
break_from='[ "$at" = "$REF" ] || stop'
break_to='[ -n "$REF" ] || stop'
