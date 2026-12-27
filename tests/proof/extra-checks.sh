# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# One failing extra-check: the gate is red, so proof names no tree and no proved-tree artifact is
# uploaded. A green one lets the tree be proved.
tree=0123456789abcdef0123456789abcdef01234567
mac=(MACOS=always 'OS=["ubuntu-latest","macos-latest"]') # the run held a macOS runner
plan='{"extra-check":true}'
check() {
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"extra-check":{"result":"failure"}}'
  want_exit 1
  want_out gate failure
  want_says 'gate: extra-check failed'
  run go-lib/proof.sh GATE=failure FULL=true EVENT=push TREE=$tree "${mac[@]}"
  want_out proof-tree ''
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"extra-check":{"result":"skipped"}}'
  want_exit 1
  want_says 'gate: extra-check was skipped, but changes said test=true'
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"extra-check":{"result":"success"}}'
  want_exit 0
}
break_file=go-lib/gate.sh
break_from='    *) reds+=("gate: $job failed") ;;
    esac
  else'
break_to='    *) : ;;
    esac
  else'
