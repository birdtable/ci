# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The update and the install are one try on one clock: the install is given the seconds the update left, so
# a try never lasts twice its limit.
# shellcheck source=tests/actions/system-packages-common.sh
. "$suite_dir/system-packages-common.sh"
break_file=actions/setup-go-lib/packages.sh
break_from='clocked "$left"'
break_to='clocked "$limit"'
check() {
  apt_stubs
  apt_run APT_TRY_SECONDS=60 "APT_PLAN=slow ok"
  want_exit 0
  grep -q '^sudo timeout --kill-after=1 60 env .* update -q$' "$out_dir/calls" || fail "the update has not the try's seconds: $(cat "$out_dir/calls")"
  grep -q '^sudo timeout --kill-after=1 [1-5][0-9] env .* install ' "$out_dir/calls" || fail "the install has not what the update left: $(cat "$out_dir/calls")"
}
