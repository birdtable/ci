#!/usr/bin/env bash
# loaded-ref: the first step of a shared action that writes (SPEC section 9). It stops unless the
# action was loaded at a 40-hex commit, so a writing action never runs at a moving main. The ref input
# is deprecated: ignored, with a notice, since it only repeated the uses: line's commit and went stale
# when a pin moved. A composite action has no job.workflow_sha (that is the caller's own commit): the commit is the one segment after
# _actions/<owner>/<repo>/ in github.action_path, never the path's last, which for an action in a
# subfolder is the folder's name. Its page: docs/nightly-report.md.
#
# In (environment): ACTION_PATH (github.action_path), ACTION_REF (github.action_ref, which GitHub
# leaves empty in some composite steps), REF (the ref input), NAME (the action's name, for messages).
# Out: one line naming the commit, or an error line and exit 1.
set -uo pipefail
name=${NAME:-action}
stop() {
  echo "::error title=$name::$name: refused: $*"
  exit 1
}

[ -z "${REF:-}" ] ||
  echo "::notice title=$name::$name: the ref input is deprecated and ignored: the commit is the one the action was loaded at; drop ref from the step's with:"
p=${ACTION_PATH:-}
p=${p//\\//}
case $p in
*/_actions/*/*/*) ;;
*) stop "it was not loaded from a uses: line at a commit: its path is '${ACTION_PATH:-}'" ;;
esac
rest=${p#*/_actions/}
rest=${rest#*/}
rest=${rest#*/}
at=${rest%%/*}
[ -n "$at" ] || stop "its path names no commit after _actions/<owner>/<repo>/: '${ACTION_PATH:-}'"
[[ $at =~ ^[0-9a-f]{40}$ ]] ||
  stop "it was loaded at '$at', not a 40-hex commit: call it at a commit"
[ -z "${ACTION_REF:-}" ] || [ "$ACTION_REF" = "$at" ] ||
  stop "it was loaded at $at but github.action_ref is '$ACTION_REF'"
echo "$name: loaded at $at"
