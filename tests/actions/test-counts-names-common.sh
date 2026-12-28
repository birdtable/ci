# shellcheck shell=bash disable=SC2154 # work is set by tests/cases.sh
# For the cases of test-counts' list of tests by name: a stream of go test events, and run.sh over it.
ev() { # $1 the action, $2 the package, $3 the test as JSON writes it, or none
  printf '{"Action":"%s","Package":"example.invalid/tc/%s"%s}\n' "$1" "$2" "${3:+,\"Test\":\"$3\"}"
}
listed() { # $1 the events, $2... more NAME=value pairs
  put events.jsonl "$1"
  run actions/test-counts/run.sh JSON=events.jsonl RUNNER_OS=macOS "${@:2}"
}
want_line() { # $1 a whole line that the log holds once
  [ "$(grep -cxF -- "$1" "$out_dir/log")" = 1 ] || { fail "the log: want the line '$1' once"; log_lines; }
}
