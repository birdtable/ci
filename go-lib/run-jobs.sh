# shellcheck shell=bash
# read_jobs: every job of one workflow run, for a release's checks and the nightly's moved check.
# actions/tree-proof/run.sh, go-lib/os-proof.sh, go-lib/moved.sh, go-lib/release-nightly-jobs.sh and
# go-lib/proof-join-run.sh source this file. Its page: docs/tree-proof.md, "A run's jobs".
#
# GitHub answers HTTP 502 to 100 jobs of a large run, each time, so the jobs are read 30 a page, 10
# pages at most, and joined. A list that is not surely the whole of one attempt is never handed on as
# if it were: a job left out could be the red one.
#
# read_jobs <run id> <the check's name>, with REPO set and the caller's ask, one read-only call of an
# API path. It sets
#   listed   {"total_count": N, "jobs": [...]}, the pages read so far, joined: no job is dropped,
#            one listed twice included
#   unread   why the list is not to be judged; empty when it is whole
# and returns 0 when the list is whole, 1 when a page's request failed (unread names the page, and the
# caller's ask holds gh's error), and 2 when GitHub answered and the answer is not a whole list.
# The jobs go to jq by its stdin, never as an argument: a run's pages are more than Linux takes in one.
read_jobs() {
  local id=$1 reader=$2 page body n whole total=''
  listed='{"total_count":0,"jobs":[]}'
  for ((page = 1; page <= 10; page++)); do
    unread="page $page"
    body=$(ask "repos/$REPO/actions/runs/$id/jobs?filter=latest&per_page=30&page=$page") || return 1
    # One JSON object with a list of jobs and their number. An empty answer is not a run with no job.
    unread="GitHub's answer for page $page of its jobs is not a list of jobs and their number"
    n=$(jq -r -s 'if length == 1 and (.[0] | type == "object" and (.jobs | type == "array") and (.total_count | type == "number"))
      then .[0].total_count else "none" end' <<<"$body" 2>/dev/null) || return 2
    n=${n%$'\r'}
    [[ $n =~ ^[0-9]{1,9}$ ]] || return 2
    total=${total:-$n}
    unread="GitHub counted $total jobs of it, and $n at page $page"
    [ "$n" = "$total" ] || return 2
    unread="its jobs could not be read"
    listed=$(jq -c -s '{total_count: .[1].total_count, jobs: (.[0].jobs + .[1].jobs)}' <<<"$listed"$'\n'"$body" 2>/dev/null) || return 2
    unread="it has $total jobs, and $reader reads 300"
    [ "$total" -le 300 ] || return 2
    [ $((page * 30)) -lt "$total" ] || break
  done
  # The answer has a name of its own: when this jq fails, on a job that is no object, unread keeps its reason.
  unread="its jobs could not be read"
  whole=$(jq -r '
    .total_count as $total | (.jobs | length) as $read
    | ([.jobs[].id | numbers] | unique | length) as $ids
    | ([.jobs[].run_attempt] | unique | length) as $attempts
    | if $read != $total then "GitHub counts \($total) jobs of it, and lists \($read)"
      elif $ids != $total then "GitHub counts \($total) jobs of it, and lists \($ids) by their id"
      elif $attempts > 1 then "its jobs are of \($attempts) attempts: it was run again while they were read"
      else "whole" end' <<<"$listed" 2>/dev/null) || return 2
  whole=${whole%$'\r'}
  [ "$whole" = whole ] || { unread=${whole:-$unread}; return 2; }
  unread=
}
