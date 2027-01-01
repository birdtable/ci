# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The jobs of 20 runs are read. When none of them had a named job run in it, it is red, though an older one is green.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    at=$(printf '2026-05-01T11:%02d:00Z' "$i")
    edit "$pr_runs" '.workflow_runs = [$run] + .workflow_runs | .total_count += 1' --argjson run "$(a_run "$((900 + i))" test.yml pull_request "$H" "$at")"
    echo '{"total_count": 0, "jobs": []}' | answer "$(jobs_of "$((900 + i))")"
  done
  find_run
  refused 'none of the 20 newest runs had a named job run in it, and no more are read'
}
break_file=go-lib/proof-join-run.sh
break_from='[ "$i" -lt "$max_read" ] ||'
break_to='true ||'
