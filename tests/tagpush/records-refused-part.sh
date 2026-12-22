# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# Plant: another failure of gh whose text holds GitHub's refusal of a workflow's pull request, in a longer
# line or as a line of its own, as a title of the caller's could put it there: red, with no link and no url.
check() {
  local said
  for said in "$no_workflow, Base ref must be a branch (createPullRequest)" \
    "pull request create failed: the title '$no_workflow' is refused" \
    "pull request create failed: the title is refused: x"$'\n'"$no_workflow" \
    "$no_workflow"$'\n''pull request create failed: HTTP 502'; do
    records_ready
    gh_refused "$said"
    rec pr
    want_exit 1
    want_says 'gh pr create failed: the branch release-records/v1 is pushed'
    want_not_says '::warning'
    want_no_summary 'pull/new'
    want_out url '<unset>'
  done
}
break_file=go-lib/tag-push-records.sh
break_from='[ "$said" = "$refused" ] ||'
break_to='[[ $said == *"$refused"* ]] ||'
