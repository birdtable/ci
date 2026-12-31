# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The good night of the nightly-jobs-night* cases ("night": "newest"), which source this file. It is no case.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
now=1796900000 # 2026-12-10T10:53:20Z
gate='nightly / gate'
raw='nightly / unit ${{ matrix.domain }}'
one="{\"workflow\": \"long-runs.yml\", \"night\": \"newest\", \"jobs\": [\"$smoke\"]}"

on_main() { # $1 event, $2... the runs GitHub lists on main, whatever their commit
  local IFS=,
  answer "repos/o/r/actions/workflows/long-runs.yml/runs?event=$1&branch=main&per_page=30" \
    "{\"total_count\":${total:-$(($# - 1))},\"workflow_runs\":[${*:2}]}"
}
history() { # $1 the night's commit, $2 GitHub's word for the tag's commit against it, $3 their merge base
  answer "repos/o/r/compare/$1...$tag?per_page=1&page=2" "{\"status\":\"$2\",\"merge_base_commit\":{\"sha\":\"${3:-$1}\"}}"
}
ended() { jq -c --arg c "$2" '. + {conclusion: $c}' <<<"$1"; } # $1 a run, $2 its conclusion
full() { jobs_of "$1" "$(a_job 'nightly / unit all')" "$(a_job "$smoke" "${2:-success}")" "$(a_job "$gate" "${2:-success}")"; }
quiet() { jobs_of "$1" "$(a_job "$raw" skipped)" "$(a_job 'nightly / deps' "${2:-success}")" "$(a_job "$gate" "${2:-success}")"; }
# No run at the tag's commit. On main, run 6, a schedule 31 hours old at an older commit, was full and green.
good_night() {
  good
  listing schedule
  listing workflow_dispatch
  on_main schedule "$(a_run 6 09 schedule completed 1 "$other")"
  on_main workflow_dispatch
  history "$other" ahead
  full 6
}
read_it() {
  run go-lib/release-nightly-jobs.sh FX="$stub/fx" REPO=o/r SHA=$tag NIGHTLY_JOBS="${1-$one}" NOW=$now GH_TOKEN=t
}
