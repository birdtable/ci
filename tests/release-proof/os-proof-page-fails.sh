# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# os-proof.sh, when GitHub fails a page of a night's jobs, the second or the first: under require red,
# under report a warning and no answer. The system on that page is never "not run by any night".
# shellcheck source=tests/release-proof/common.sh
. "$suite_dir/common.sh"
check() {
  local p
  for p in 2 1; do
    night success
    rm "$stub/page-$p.json"
    proof require
    want_exit 1
    want_says "os-proof: GitHub did not list run 40's jobs, page $p: gh: Server Error (HTTP 502)"
    want_not_says 'not run by any night'
    proof report
    want_exit 0
    want_says "::warning title=os-proof::GitHub did not list run 40's jobs, page $p: gh: Server Error (HTTP 502)"
    want_out os-proof '{}'
  done
}
# A page that fails is passed over, and the jobs read before it are judged.
break_file=go-lib/os-proof.sh
break_from='  1) unanswered "GitHub did not list run $id'"'"'s jobs, $unread" ;;'
break_to='  1) ;;'
