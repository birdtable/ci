#!/usr/bin/env bash
# api-calls: counts the GitHub API calls a job makes through the gh command, and reports the count.
# Its page: docs/api-calls.md.
#
#   api-calls.sh start    puts a counting gh first on PATH for the steps after it
#   api-calls.sh report   writes the count to the job summary and to the step output api-calls
#
# In (environment): RUNNER_TEMP; JOB, the job's name, for report; GITHUB_PATH and GITHUB_ENV for start; API_CALLS_LOG for report;
# GITHUB_OUTPUT and GITHUB_STEP_SUMMARY for report (stdout when unset).
#
# The count is a floor. It counts each run of gh that talks to the API, once: a run with --paginate
# makes more than one call, and is counted once and named as paginated beside the count. It does not
# see a call an action makes by itself (checkout, cache, upload-artifact), nor curl.
set -euo pipefail

mode=${1:-${MODE:-}}

case $mode in
start)
  : "${RUNNER_TEMP:?}"
  dir=$RUNNER_TEMP/api-calls
  # A second start in the job keeps the first one's shim and log, and never wraps the shim in a shim.
  if [ -n "${API_CALLS_LOG:-}" ]; then
    echo "api-calls: already counting in this job"
    exit 0
  fi
  real=$(command -v gh || true)
  [ -n "$real" ] || { echo "::error title=api-calls::gh is not on PATH, so there is nothing to count"; exit 1; }
  mkdir -p "$dir/bin"
  : >"$dir/log"
  # The path of the real gh is written into the shim, so the shim never finds itself.
  {
    echo '#!/usr/bin/env bash'
    echo 'case "${1:-}" in'
    echo '  "" | auth | config | alias | completion | help | version | extension | ext | -h | --help | --version) ;;'
    echo '  *)'
    echo '    kind=call'
    echo '    for a in "$@"; do [ "$a" = --paginate ] && kind=paginated; done'
    echo '    echo "$kind" >>"$API_CALLS_LOG" 2>/dev/null || true'
    echo '    ;;'
    echo 'esac'
    printf 'exec %q "$@"\n' "$real"
  } >"$dir/bin/gh"
  chmod +x "$dir/bin/gh"
  echo "$dir/bin" >>"${GITHUB_PATH:-/dev/null}"
  echo "API_CALLS_LOG=$dir/log" >>"${GITHUB_ENV:-/dev/null}"
  echo "api-calls: counting gh calls to $dir/log"
  ;;
report)
  log=${API_CALLS_LOG:-}
  calls=0
  paginated=0
  if [ -n "$log" ] && [ -f "$log" ]; then
    calls=$(wc -l <"$log" | tr -d ' ')
    paginated=$(grep -c '^paginated$' "$log" || true)
  fi
  line="api-calls: ${JOB:-job} $calls"
  [ "$paginated" -eq 0 ] || line="$line (at least: $paginated paginated)"
  echo "$line"
  echo "$line" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
  echo "api-calls=$calls" >>"${GITHUB_OUTPUT:-/dev/stdout}"
  # The file the job uploads as the artifact api-calls-<job id>, which verdict adds up.
  if [ -n "${RUNNER_TEMP:-}" ]; then
    mkdir -p "$RUNNER_TEMP/api-calls-out"
    echo "$calls" >"$RUNNER_TEMP/api-calls-out/count"
  fi
  ;;
*)
  echo "usage: api-calls.sh start|report" >&2
  exit 2
  ;;
esac
