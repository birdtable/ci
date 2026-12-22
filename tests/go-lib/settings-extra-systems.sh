# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A system an extra-checks entry names is any label GitHub hosts, in checks-os or not. One GitHub does not
# host is refused by its name, unless checks-os or runner names it: no runner has a mistyped label, so its
# job would wait and never be red.
settings() { # $1 the entry's systems, $2... other settings
  run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=[\"a\",{\"task\":\"link\",\"systems\":$1}]" "${@:2}"
}
refused() { # $1 the label the refusal names, as JSON
  want_exit 1
  want_says "go-lib: refused: extra-checks names the system $1, which is not a label GitHub hosts: only checks-os or runner can name one that GitHub does not host"
}
check() {
  settings '["ubuntu-24.04-arm"]' 'CHECKS_OS=["ubuntu-latest"]'
  want_exit 0
  settings '["ubuntu-24.04-arm","windows-11-arm","macos-15-intel","xcode-27"]'
  want_exit 0
  settings '["ubuntu-24.4-arm"]' 'CHECKS_OS=["ubuntu-latest"]'
  refused '"ubuntu-24.4-arm"'
  settings '["ubuntu-latest","ubuntu-24.4-arm"]'
  refused '"ubuntu-24.4-arm"'
  settings '["ubuntu-24.4-arm"]' 'CHECKS_OS=["ubuntu-latest","ubuntu-24.4-arm"]'
  want_exit 0
  settings '["ubuntu-24.4-arm"]' RUNNER=ubuntu-24.4-arm
  want_exit 0
  # os-pr is not one of the two: go-lib.yml's legs, not its checks.
  settings '["ubuntu-24.4-arm"]' 'OS_PR=["ubuntu-24.4-arm"]'
  refused '"ubuntu-24.4-arm"'
  # The list's own comments and blank lines are no labels, and a label is one line of the message.
  settings '[""]'
  refused '""'
  settings '["# The runner labels GitHub hosts"]'
  refused '"# The runner labels GitHub hosts"'
  settings '["a\nb"]'
  refused '"a\nb"'
}
break_file=go-lib/hosted-runners.txt
break_from='ubuntu-24.04-arm
'
break_to=''
