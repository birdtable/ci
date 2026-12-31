# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a night at a commit outside the history of the tag's is red, though an older
# night in it was green.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local newer=3333333333333333333333333333333333333333 word
  for word in behind diverged; do
    good_night
    on_main workflow_dispatch "$(a_run 7 10 workflow_dispatch completed 1 "$newer")"
    full 7
    history "$newer" "$word" "$tag"
    red_for "run 7 (workflow_dispatch), ran at $newer, which is not in the history of the tag's commit $tag"
  done
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ "$has" = yes ] ||'
break_to='true ||'
