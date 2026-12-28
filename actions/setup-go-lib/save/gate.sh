# setup-go-lib/save's gate: says what this job may write, as save (the Go cache) and save-tools (the
# shared tools' entry), each true or false in GITHUB_OUTPUT, with the reason in the log and the job
# summary. Both need main's ref and the workspace's checkout at the run's own commit. Then:
#
#   schedule, workflow_dispatch   the Go cache, unless the entry restored is the key's own, and the
#                                 shared tools after a miss
#   push                          the shared tools after a miss, and never the Go cache
#   any other event               nothing, whatever its ref
#
# Every value comes through env:
#
#   REF, EVENT     the run's ref and event
#   SHA            the run's commit, GITHUB_SHA
#   WORKSPACE      the folder whose checkout must be SHA, the job's workspace
#   SETUP_GO_LIB_KEY, SETUP_GO_LIB_HIT   what setup-go-lib restored
#   SETUP_GO_LIB_TOOLS_KEY, SETUP_GO_LIB_TOOLS_HIT   what its shared-tools step restored or installed, when
#                  it ran (the key is empty when it did not): the tools entry is written only after a
#                  miss: not when it was restored whole (exact), nor when cache was off
#
# The events are named one by one: pull_request_target, workflow_run and issue_comment run on main's
# ref too, with what a pull request's author wrote in reach, and none of them writes.
#
# A job on main's ref that checks out a commit an input names builds that commit's code: its HEAD
# is not SHA, and it saves nothing, so main's runs never read what another commit built.
set -u
if [ -z "${SETUP_GO_LIB_KEY:-}" ]; then
  echo "::error title=setup-go-lib/save::no setup-go-lib step ran in this job"
  exit 1
fi
save=false
save_tools=false
why="$EVENT on $REF reads the cache only"
writes=
case $EVENT in
  schedule | workflow_dispatch) writes=all ;;
  push) writes=tools ;;
esac
if [ "$REF" = refs/heads/main ] && [ -n "$writes" ]; then
  head=$(git -C "$WORKSPACE" rev-parse --verify -q HEAD 2>/dev/null || true)
  if [ "$head" != "$SHA" ]; then
    why="main's $EVENT checked out ${head:-no commit}, not its own $SHA, and saves nothing"
  else
    if [ "$writes" = tools ]; then
      why="main's $EVENT writes no Go cache"
    elif [ "$SETUP_GO_LIB_HIT" = exact ]; then
      why="the cache has $SETUP_GO_LIB_KEY already"
    else
      save=true
      why="main's $EVENT writes $SETUP_GO_LIB_KEY"
    fi
    if [ -n "${SETUP_GO_LIB_TOOLS_KEY:-}" ]; then
      if [ "${SETUP_GO_LIB_TOOLS_HIT:-}" = miss ]; then
        save_tools=true
        why="$why; main's $EVENT writes the shared tools, $SETUP_GO_LIB_TOOLS_KEY"
      else
        why="$why; the shared tools are ${SETUP_GO_LIB_TOOLS_HIT:-unread} and are not written"
      fi
    fi
  fi
fi
echo "save=$save" >> "$GITHUB_OUTPUT"
echo "save-tools=$save_tools" >> "$GITHUB_OUTPUT"
echo "setup-go-lib/save: $why"
echo "setup-go-lib/save: $why" >> "$GITHUB_STEP_SUMMARY"
echo "at=$(date +%s)" >> "$GITHUB_OUTPUT"
