# shellcheck shell=bash disable=SC2034,SC2154
# What the shared-tools-gate cases share: setup-go-lib/save's gate, run on a checkout of its own.
break_file=actions/setup-go-lib/save/gate.sh
gate() { # $1 ref, $2 event, $3 the cache's hit, $4 the shared tools' key, $5 their hit
  run actions/setup-go-lib/save/gate.sh "WORKSPACE=$work" "SHA=$sha" "REF=$1" "EVENT=$2" \
    SETUP_GO_LIB_KEY=k "SETUP_GO_LIB_HIT=$3" "SETUP_GO_LIB_TOOLS_KEY=$4" "SETUP_GO_LIB_TOOLS_HIT=$5"
  want_exit 0
}
want_saves() { # $1 the Go cache's save, $2 the shared tools'
  want_out save "$1"
  want_out save-tools "$2"
}
