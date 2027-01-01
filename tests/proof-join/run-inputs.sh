# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# workflow, by-hand-workflow, proofs and the default branch are held to their form before GitHub is asked anything.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  for w in test.yml ../test.yml .github/workflows/a/b.yml '.github/workflows/test.yml?x=1' .github/workflows/test.json ''; do
    find_run "WORKFLOW=$w"
    refused "workflow is '$w', not a file in .github/workflows"
  done
  find_run BY_HAND_WORKFLOW=proofs.yml
  refused "by-hand-workflow is 'proofs.yml', not a file in .github/workflows"
  for b in '' 'a b' ../x a..b -x; do
    find_run "DEFAULT_BRANCH=$b"
    refused "the default branch is '$b', not a plain branch name"
  done
}
break_file=go-lib/proof-join-run.sh
break_from='^\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml$'
break_to='^\.github/workflows/.+\.ya?ml'
