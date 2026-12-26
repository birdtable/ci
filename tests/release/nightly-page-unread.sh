# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh, when GitHub answers and the pages are not the whole list: an empty answer, no
# count, no list, a page short of a job, a count that moves. Each is red, and never "no job named".
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
deps_job='{"name":"nightly / deps","status":"completed","conclusion":"success"}'
not_whole() { # $1 what the refusal says, $2 page 1, $3 page 2, "" for none
  good
  page 7 1 "$2"
  [ -z "${3:-}" ] || page 7 2 "$3"
  red_for "$1"
  want_not_says 'has no job named'
}
check() {
  local short='the jobs of run 7 of long-runs.yml could not all be read'
  not_whole "$short" ''
  not_whole "$short" "{\"jobs\":[$deps_job]}"
  not_whole 'reading the jobs of run 7 of long-runs.yml: ' '{"total_count":1}'
  not_whole "$short" "{\"total_count\":3,\"jobs\":[$deps_job]}" '{"total_count":3,"jobs":[{"name":"nightly / fuzz","conclusion":"success"}]}'
  not_whole "$short" "{\"total_count\":1,\"jobs\":[$deps_job]}" '{"total_count":2,"jobs":[{"name":"nightly / fuzz","conclusion":"success"}]}'
}
# The pages are judged whatever they held.
break_file=go-lib/release-nightly.sh
break_from='[ "$whole" = yes ] || refuse'
break_to='true || refuse'
