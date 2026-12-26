# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A first try that hangs, in its update or in its install, is cut; dpkg is mended, the mirror list becomes
# Ubuntu's main mirror over https, and the second try updates and installs: green.
# shellcheck source=tests/actions/system-packages-common.sh
. "$suite_dir/system-packages-common.sh"
break_file=actions/setup-go-lib/packages.sh
break_from='  try 2
'
break_to=''
check() {
  local plan
  for plan in 'ok hang ok ok' 'hang ok ok'; do
    apt_stubs
    apt_run "APT_PLAN=$plan"
    want_exit 0
    want_says 'the second try goes to archive.ubuntu.com'
    want_says 'system packages installed'
    [ "$(calls apt-get)" = "$(wc -w <<<"$plan" | tr -d ' ')" ] || fail "'$plan' ran: $(cat "$out_dir/calls")"
    [ "$(calls 'dpkg --configure -a')" = 1 ] || fail "dpkg was not mended once: $(cat "$out_dir/calls")"
    grep -q 'https://archive.ubuntu.com/ubuntu/' "$out_dir/etc/apt-mirrors.txt" || fail "the mirror list was not rewritten"
  done
}
