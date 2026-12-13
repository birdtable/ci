# setup-go-lib/save's gate: says whether this job may write the cache, as save=true or save=false in
# GITHUB_OUTPUT, with the reason in the log and the job summary. It may when the run is main's
# schedule or dispatch, the workspace's checkout is the run's own commit, and the entry restored is
# not the key's own. Every value comes through env:
#
#   REF, EVENT     the run's ref and event
#   SHA            the run's commit, GITHUB_SHA
#   WORKSPACE      the folder whose checkout must be SHA, the job's workspace
#   SETUP_GO_LIB_KEY, SETUP_GO_LIB_HIT   what setup-go-lib restored
#   SETUP_GO_LIB_TOOLS_KEY, SETUP_GO_LIB_TOOLS_HIT   what its shared-tools step restored or installed, when
#                  it ran (the key is empty when it did not): the tools entry is written on the same
#                  terms, as save-tools, and only after a miss: not when it was restored whole (exact),
#                  nor when cache was off
#
# A job dispatched on main that checks out a commit an input names builds that commit's code on
# main's ref: its HEAD is not SHA, and it saves nothing, so main's runs never read what another
# commit built.
set -u
if [ -z "${SETUP_GO_LIB_KEY:-}" ]; then
  echo "::error title=setup-go-lib/save::no setup-go-lib step ran in this job"
  exit 1
fi
save=false
save_tools=false
why="$EVENT on $REF reads the cache only"
if [ "$REF" = refs/heads/main ] && { [ "$EVENT" = schedule ] || [ "$EVENT" = workflow_dispatch ]; }; then
  head=$(git -C "$WORKSPACE" rev-parse --verify -q HEAD 2>/dev/null || true)
  if [ "$head" != "$SHA" ]; then
    why="main's $EVENT checked out ${head:-no commit}, not its own $SHA, and saves nothing"
  else
    if [ "$SETUP_GO_LIB_HIT" = exact ]; then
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
