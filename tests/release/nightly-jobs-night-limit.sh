# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": of the newest 30 runs on main, or at the tag's commit, none is a full night: red,
# though an older one is and was green.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local many=() i total
  for ((i = 101; i <= 129; i++)); do many+=("$(a_run "$i" 10 workflow_dispatch queued 1 "$other")"); done
  many+=("$(a_run 130 10 workflow_dispatch completed 1 "$other")")
  good_night
  quiet 130
  total=45
  on_main workflow_dispatch "${many[@]}"
  red_for "none of the newest 30 runs of long-runs.yml on main is a full night that has completed"
  good_night
  listing workflow_dispatch "${many[@]//$other/$tag}"
  quiet 130
  red_for "none of the newest 30 runs of long-runs.yml on main at $tag is a full night that has completed"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='"newest" then .[:$walk]'
break_to='"newest" then .[:99]'
