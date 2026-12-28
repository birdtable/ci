# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With a task no package is cut, whatever the test times say: the task runs a package whole, so the plan has no
# share and no table.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  put tests.json '{"macos-latest":{"./kern":{"tests":{"TestA":90,"TestB":20},"rest":8}}}'
  run go-lib/split.sh "${in[@]}" TASK=test
  want_exit 0
  want_jq split '[.["macos-latest"].jobs[].shares[]] == []' 'no share with a task'
  want_jq split '[.["macos-latest"].jobs[].pkgs | split(" ")[]] | sort == ["./cli","./eng","./eng/sub","./gate","./kern"]' 'each package whole, once'
  want_not_says 'dealt by their time on main'
}
break_file=go-lib/split.sh
break_from='[ -z "${TASK:-}" ] || share=false'
break_to='[ -n "${TASK:-}" ] || share=false'
