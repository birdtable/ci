# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# actions/verdict/api-calls-sweep.sh finds a run's verdict job by either name, a pull request's verdict and a
# nightly's nightly-verdict, bare or under a caller's job, and takes no other name that ends in verdict.
# The stubbed gh applies the script's own --jq to each run's jobs.
check() {
  stub_cmd gh 'for a in "$@"; do expr=$a; done
case "$*" in
*orgs/o/repos*) echo alpha ;;
*actions/runs\?*) printf "1 https://u/1\n2 https://u/2\n3 https://u/3\n4 https://u/4\n" ;;
*actions/runs/1/jobs*) echo "{\"jobs\":[{\"id\":11,\"name\":\"verdict\"}]}" | jq -r "$expr" ;;
*actions/runs/2/jobs*) echo "{\"jobs\":[{\"id\":22,\"name\":\"nightly-verdict\"}]}" | jq -r "$expr" ;;
*actions/runs/3/jobs*) echo "{\"jobs\":[{\"id\":33,\"name\":\"canary / nightly-verdict\"}]}" | jq -r "$expr" ;;
*actions/runs/4/jobs*) echo "{\"jobs\":[{\"id\":44,\"name\":\"other-verdict\"}]}" | jq -r "$expr" ;;
*check-runs/11/annotations*) echo "run 10" ;;
*check-runs/22/annotations*) echo "run 20" ;;
*check-runs/33/annotations*) echo "run 30" ;;
*check-runs/44/annotations*) echo "run 40" ;;
*) echo "stub gh: unexpected $*" >&2; exit 1 ;;
esac'
  run actions/verdict/api-calls-sweep.sh ORG=o
  want_exit 0
  want_says '| 10 | alpha | https://u/1 |'
  want_says '| 20 | alpha | https://u/2 |'
  want_says '| 30 | alpha | https://u/3 |'
  want_not_says 'https://u/4'
}
break_file=actions/verdict/api-calls-sweep.sh
break_from='(nightly-)?verdict$'
break_to='verdict$'
