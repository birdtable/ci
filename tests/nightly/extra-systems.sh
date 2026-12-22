# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-nightly takes the systems go-lib.yml takes for an extra-check, so a caller hands both the same
# extra-checks: any label GitHub hosts, in os-pr and os-extra or not. One it does not host is refused by its
# name, unless os-pr or os-extra names it.
settings() { # $1 the entry's system, $2 os-pr, $3 os-extra
  run go-lib/settings.sh NIGHTLY=true "OS_PR=$2" "OS_EXTRA=$3" "EXTRA_CHECKS=[{\"task\":\"link\",\"systems\":[\"$1\"]}]"
}
check() {
  settings ubuntu-24.04-arm '["ubuntu-latest"]' '[]'
  want_exit 0
  settings ubuntu-24.4-arm '["ubuntu-latest"]' '["windows-latest"]'
  want_exit 1
  want_says 'go-lib: refused: extra-checks names the system "ubuntu-24.4-arm", which is not a label GitHub hosts: only os-pr or os-extra can name one that GitHub does not host'
  settings ubuntu-24.4-arm '["ubuntu-latest","ubuntu-24.4-arm"]' '[]'
  want_exit 0
  settings ubuntu-24.4-arm '["ubuntu-latest"]' '["ubuntu-24.4-arm"]'
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='  [ -z "$stranger" ] ||'
break_to='  true ||'
