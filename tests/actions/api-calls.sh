# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib/api-calls.sh: start puts a counting gh first on PATH and names its log; the shim counts each
# run of gh that talks to the API once, a --paginate run as paginated, and leaves gh auth, --version
# and the like uncounted; every run still reaches the real gh with its arguments; report writes the
# count and the paginated number, named for the job, to the summary and to the api-calls output; a job
# that never started counting reports 0.
check() {
  stub_cmd gh 'echo "real gh $*"'
  run go-lib/api-calls.sh MODE=start "GITHUB_PATH=$out_dir/path" "GITHUB_ENV=$out_dir/env"
  want_exit 0
  grep -qx "$out_dir/api-calls/bin" "$out_dir/path" || fail "GITHUB_PATH: want the shim's folder, got '$(cat "$out_dir/path" 2>/dev/null)'"
  grep -qx "API_CALLS_LOG=$out_dir/api-calls/log" "$out_dir/env" || fail "GITHUB_ENV: want API_CALLS_LOG, got '$(cat "$out_dir/env" 2>/dev/null)'"

  shim=$out_dir/api-calls/bin/gh
  export API_CALLS_LOG=$out_dir/api-calls/log
  [ "$("$shim" api repos/x/y)" = "real gh api repos/x/y" ] || fail "the shim did not pass its arguments to the real gh"
  "$shim" api --paginate repos/x/z >/dev/null
  "$shim" pr view 4 >/dev/null
  "$shim" auth status >/dev/null
  "$shim" --version >/dev/null
  [ "$(wc -l <"$API_CALLS_LOG" | tr -d ' ')" = 3 ] || fail "want 3 counted runs, got '$(tr '\n' ' ' <"$API_CALLS_LOG")'"
  unset API_CALLS_LOG

  run go-lib/api-calls.sh MODE=report "API_CALLS_LOG=$out_dir/api-calls/log" JOB=test
  want_exit 0
  want_out api-calls 3
  want_summary 'api-calls: test 3 (at least: 1 paginated)'

  run go-lib/api-calls.sh MODE=report JOB=lint
  want_exit 0
  want_out api-calls 0
  want_summary 'api-calls: lint 0'
  want_no_summary 'paginated'

  run go-lib/api-calls.sh MODE=nonsense
  want_exit 2
}
break_file=go-lib/api-calls.sh
break_from=' auth | config |'
break_to=' config |'
