# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib/save's gate asks for main's ref, whole: a push, a schedule or a dispatch on another branch or a
# tag writes nothing, one named like main included.
# shellcheck source=tests/actions/shared-tools-gate-common.sh
. "$suite_dir/shared-tools-gate-common.sh"
break_from='if [ "$REF" = refs/heads/main ] && [ -n "$writes" ]; then'
break_to='if [ -n "$writes" ]; then'
check() {
  local event ref
  put f 1
  sha=$(commit_work c)
  for ref in refs/heads/topic refs/heads/main2 refs/heads/x/main refs/tags/main refs/tags/v1.0.0 main ''; do
    for event in push schedule workflow_dispatch; do
      gate "$ref" "$event" miss tk miss
      want_saves false false
    done
  done
}
