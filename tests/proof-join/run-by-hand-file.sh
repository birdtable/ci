# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A run by hand counts only when its file at the commit is started by a workflow_dispatch without inputs alone: a run's
# record does not show its inputs. Each way to write that alone is read.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  no_pull_hand() {
    new_world
    no_pull
    add_run "$hand_runs" 901 proofs.yml workflow_dispatch "$S" 2026-05-01T13:00:00Z
  }
  for on in 'on: workflow_dispatch' 'on: [workflow_dispatch]' 'on: {workflow_dispatch: }'; do
    no_pull_hand
    hand_says "$on" 'jobs: {}'
    find_run
    proven_by 901
  done
  for on in 'on: {workflow_dispatch: {inputs: {only: {type: string}}}}' 'on: {workflow_dispatch: , push: }' 'on: [workflow_dispatch, push]' 'on: push'; do
    no_pull_hand
    hand_says "$on" 'jobs: {}'
    find_run
    refused "no run by hand counts for $S: $by_hand at $S is started by more than a workflow_dispatch without inputs"
  done
  no_pull_hand
  gone "$hand_file"
  find_run
  refused "no run by hand counts for $S: $S holds no file $by_hand"
  no_pull_hand
  down "$hand_file"
  find_run
  refused "could not ask GitHub for $by_hand at $S, which takes contents: read"
}
break_file=go-lib/proof-join-run.sh
break_from='if [ "$only" != true ]; then'
break_to='if false; then'
