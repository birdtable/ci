# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# loaded-ref.sh (SPEC section 9, tests/actions/loaded-ref), over action_path values as the runner
# records them: an action loaded @main passes, and so does a commit, for an action in a subfolder (the
# path's last segment is the folder, never the ref), and on Windows' backslashes. Another branch, a tag,
# Main, a short sha, a ref that only starts with main/, one whose path has an empty segment where the ref
# goes, and a local path each stop with the reason. The ref input is
# deprecated and ignored: a stale ref (another commit, or not a commit) still passes, at the commit the
# path names, with a notice. An action_ref that disagrees with the path stops.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
other=d8329fc1cc938780ffdd9f94e0d364e0ea74f579
at() { # $1 action_path, $@ more NAME=value
  run actions/nightly-report/loaded-ref.sh NAME=nightly-report "ACTION_PATH=$1" "${@:2}"
}
check() {
  at "/opt/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report"
  want_exit 0
  want_says "nightly-report: loaded at $sha"
  at "D:\\a\\_actions\\birdtable\\ci\\$sha\\actions\\nightly-report" "ACTION_REF=$sha"
  want_exit 0

  # A stale ref reports at the commit loaded, and says the input is deprecated.
  at "/opt/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report" "REF=$other"
  want_exit 0
  want_says "nightly-report: loaded at $sha"
  want_says "::notice title=nightly-report::nightly-report: the ref input is deprecated and ignored"
  at "/opt/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report" REF=main
  want_exit 0
  want_says "the ref input is deprecated and ignored"

  at /opt/runner/work/_actions/birdtable/ci/main/actions/nightly-report
  want_exit 0
  want_says 'nightly-report: loaded at main'
  at /opt/runner/work/_actions/birdtable/ci/main/actions/nightly-report ACTION_REF=main
  want_exit 0
  local ref
  for ref in my-branch v1 Main 1c78c04; do
    at "/opt/runner/work/_actions/birdtable/ci/$ref/actions/nightly-report" "ACTION_REF=$ref"
    want_exit 1
    want_says "nightly-report: refused: it was loaded at '$ref', neither main nor a 40-hex commit"
  done
  at /opt/runner/work/_actions/birdtable/ci/main/x/actions/nightly-report
  want_exit 1
  want_says "nightly-report: refused: its path is not main's own actions/nightly-report"
  at /opt/runner/work/_actions/birdtable/ci/main/actions/nightly-report "ACTION_REF=$sha"
  want_exit 1
  want_says "nightly-report: refused: it was loaded at main but github.action_ref is '$sha'"
  at /opt/runner/work/_actions/birdtable/ci//actions/nightly-report
  want_exit 1
  want_says 'nightly-report: refused: its path names no ref after _actions/<owner>/<repo>/'
  at "/opt/runner/work/_actions/birdtable/ci/$sha/actions/nightly-report" ACTION_REF=main
  want_exit 1
  want_says "nightly-report: refused: it was loaded at $sha but github.action_ref is 'main'"
  at /opt/runner/work/ci/ci/actions/nightly-report
  want_exit 1
  want_says 'nightly-report: refused: it was not loaded from a uses: line'
}
break_file=actions/nightly-report/loaded-ref.sh
break_from='[ -z "${REF:-}" ] ||'
break_to='[ -z "${REF:-}" ] || [ "$REF" = "$at" ] || stop "ref differs" ||'
