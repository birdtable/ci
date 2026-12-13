# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job guarded by needs.changes.result == 'success' also says !cancelled(): the implicit success()
# is false while an ancestor, the modules job, was skipped, so without it every default caller's jobs skip.
check() {
  local bad
  bad=$(grep -E "^    if: .*needs\.changes\.result == 'success'" "$CI/.github/workflows/go-lib.yml" | grep -vE '!cancelled\(\)|always\(\)') || true
  [[ -z $bad ]] || fail "a job guarded by changes lacks !cancelled(): $bad"
}
