# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# Plant: a repository where no workflow may open a pull request. The records branch is pushed, gh is
# refused with GitHub's one line, and pr is green: a warning and the summary hold the link that opens the
# pull request by hand, and url is empty.
check() {
  records_ready
  gh_refused "$no_workflow"
  rec pr
  want_exit 0
  want_says '::warning title=go-lib::tag-push: records-pr: no workflow may open a pull request in o/r'
  want_says "$no_workflow"
  want_says 'https://github.com/o/r/pull/new/release-records/v1'
  want_summary 'release-records/v1, with no pull request yet'
  want_summary 'https://github.com/o/r/pull/new/release-records/v1'
  want_out url ''
  git -C "$rem" rev-parse -q --verify refs/heads/release-records/v1 >/dev/null || fail 'the records branch is not on the remote'
}
break_file=go-lib/tag-push-records.sh
break_from='[ "$said" = "$refused" ] ||'
break_to='false ||'
