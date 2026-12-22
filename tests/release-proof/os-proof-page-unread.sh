# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# os-proof.sh, when GitHub answers and the answer is not the whole list: an empty answer, one with no
# count, one with no list, a job missing, a count that moves, two attempts. Under require red, under report no answer.
# shellcheck source=tests/release-proof/common.sh
. "$suite_dir/common.sh"
not_whole() { # $1 the page, $2 its text, $3 what os-proof says
  night success
  printf '%s' "$2" >"$stub/page-$1.json"
  proof require
  want_exit 1
  want_says "os-proof: GitHub's list of run 40's jobs is not whole: $3"
  want_not_says 'not run by any night'
  proof report
  want_exit 0
  want_out os-proof '{}'
}
check() {
  local leg='"name":"nightly / os-leg macos-latest core","conclusion":"success"'
  not_whole 1 '' "GitHub's answer for page 1 of its jobs is not a list of jobs and their number"
  not_whole 2 '' "GitHub's answer for page 2 of its jobs is not a list of jobs and their number"
  not_whole 1 "{\"jobs\":[{\"id\":1,$leg}]}" "GitHub's answer for page 1 of its jobs is not a list of jobs and their number"
  not_whole 1 '{"total_count":0}' "GitHub's answer for page 1 of its jobs is not a list of jobs and their number"
  not_whole 2 '{"total_count":31,"jobs":[]}' 'GitHub counts 31 jobs of it, and lists 30'
  not_whole 2 "{\"total_count\":32,\"jobs\":[{\"id\":31,$leg}]}" 'GitHub counted 31 jobs of it, and 32 at page 2'
  not_whole 2 "{\"total_count\":31,\"jobs\":[{\"id\":31,\"run_attempt\":2,$leg}]}" 'its jobs are of 2 attempts'
}
# A list that is not whole is judged as it is.
break_file=go-lib/os-proof.sh
break_from='  *) unanswered "GitHub'"'"'s list of run $id'"'"'s jobs is not whole: $unread" ;;'
break_to='  *) ;;'
