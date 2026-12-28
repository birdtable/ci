# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# go-tools.sh: go-tools.yml runs on a push to main alone, with a prepare that is a plain path and a tools-bin.
# Any other event is refused, on main's ref too (a schedule or a dispatch there would let the save write the Go
# cache), and so is any other ref.
break_file=go-lib/go-tools.sh
break_from='[ "${EVENT-}" = push ] ||'
break_to='[ -n "${EVENT-}" ] ||'
tools() { # $@ NAME=value over a call that runs
  run go-lib/go-tools.sh EVENT=push REF=refs/heads/main PREPARE=gate/ci-prepare.sh TOOLS_BIN=.tools/bin "$@"
}
refused() { # $1 what the log says of the call just run
  want_exit 1
  want_says "::error title=go-lib::go-tools: $1"
  want_says "so nothing runs"
}
check() {
  local v
  tools
  want_exit 0
  want_says "go-tools: on main's push, gate/ci-prepare.sh fills .tools/bin when its entry is a miss"
  for v in schedule workflow_dispatch pull_request pull_request_target workflow_run issue_comment merge_group ''; do
    tools "EVENT=$v"
    refused "the event is '$v', not a push"
  done
  for v in refs/heads/topic refs/heads/main2 refs/tags/main main ''; do
    tools "REF=$v"
    refused "the ref is '$v', not refs/heads/main"
  done
  tools PREPARE=
  refused "prepare is empty"
  for v in 'a b.sh' 'a;b' '$(x)' $'a\nb'; do
    tools "PREPARE=$v"
    refused "prepare holds a character outside"
  done
  for v in /etc/x.sh ../x.sh a/../x.sh ./x.sh -x.sh; do
    tools "PREPARE=$v"
    refused "prepare is not a plain path"
  done
  tools TOOLS_BIN=
  refused "tools-bin is empty"
}
