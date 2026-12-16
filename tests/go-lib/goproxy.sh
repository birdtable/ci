# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Every go-lib job fetches the caller's modules through the public proxy alone: go-lib.yml sets GOPROXY once, in
# the workflow's env, and no job or step sets it again, so no job loses it. A private module keeps its own
# GOPRIVATE and GONOPROXY (the modules job's copy), which send it past the proxy. go-lib.yml as it is says so.
check() {
  local w=$CI/.github/workflows/go-lib.yml top n
  # The workflow's own env (the lines of its top-level env: block) names the public proxy alone.
  top=$(awk '/^env:/{e=1; next} e && /^[^ #]/{e=0} e' "$w" | grep -E '^  GOPROXY: ') || fail "go-lib.yml's top-level env has no GOPROXY"
  [ "$top" = '  GOPROXY: https://proxy.golang.org' ] || fail "go-lib.yml's GOPROXY is not the public proxy alone: $top"
  # No other line sets it: a job's or a step's env would replace the default for that job.
  n=$(grep -cE '^ +GOPROXY:' "$w" || true)
  [ "$n" = 1 ] || fail "go-lib.yml sets GOPROXY $n times, not once at the top: a job that sets its own loses the default"
  # No job wipes the variable from the environment, or exports another value.
  ! grep -nE 'unset GOPROXY|GOPROXY=|GOFLAGS=.*-mod=vendor|GOPROXY=off' "$w" || fail "go-lib.yml changes GOPROXY inside a job"
}
break_file=.github/workflows/go-lib.yml
break_from='  GOPROXY: https://proxy.golang.org
  CI_STAGE:'
break_to='  CI_STAGE:'
