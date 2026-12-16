# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Each name of private-modules is judged before any app token is minted for it, by lib.sh's one
# private_modules_refusal: go-release.yml's guard (release-settings.sh) and go-release-proof.yml's proof
# (release-plan.sh) read private-modules and job modules needs that job; go-lib.yml's modules job, which
# follows no planner, runs release-modules.sh's check step before its token step. The three scripts call
# the shared check and hold no copy of it.
break_file=.github/workflows/go-lib.yml
break_from='          STEP: check'
break_to='          STEP: fetch'
check() {
  local w=$CI/.github/workflows f s
  # go-lib.yml: in job modules, a check step before the token is minted.
  awk '/^  [a-z][a-z0-9-]*:$/ { m = ($0 == "  modules:") }
    m && /^          STEP: check$/ { c = NR }
    m && /run: bash "\$RUNNER_TEMP\/birdtable-ci\/go-lib\/release-modules.sh"$/ && c && NR - c < 6 { ran = 1 }
    m && /create-github-app-token@/ { mint = NR; exit }
    END { exit !(ran && c && mint && c < mint) }' "$w/go-lib.yml" ||
    fail "go-lib.yml's modules job does not run release-modules.sh's check step before it mints the app token"
  # go-release.yml and go-release-proof.yml: the planner reads private-modules, and modules needs it.
  for f in go-release:guard:release-settings go-release-proof:proof:release-plan; do
    IFS=: read -r wf job s <<<"$f"
    awk -v job="  $job:" -v s="$s" '/^  [a-z][a-z0-9-]*:$/ { j = $0 }
      j == job && /^          PRIVATE_MODULES: \$\{\{ inputs\.private-modules \}\}$/ { pm = 1 }
      j == job && index($0, "go-lib/" s ".sh\"") && pm { ok = 1 }
      END { exit !ok }' "$w/$wf.yml" || fail "$wf.yml's $job job does not pass private-modules to $s.sh"
    awk -v job="$job" '/^  [a-z][a-z0-9-]*:$/ { m = ($0 == "  modules:") }
      m && /^    needs:/ { n = $0; exit }
      END { exit !(n ~ ("[[ ,]" job "[],]|needs: " job "$")) }' "$w/$wf.yml" || fail "$wf.yml's modules job does not need $job"
  done
  # One check, in lib.sh: each script calls it, and none tests a name itself.
  for s in release-settings release-plan release-modules; do
    grep -q 'private_modules_refusal "' "$CI/go-lib/$s.sh" || fail "$s.sh does not call private_modules_refusal"
    # The dots-alone test is the names check's own: a copy of it holds it.
    ! grep -qF 'test("^\\.+$")' "$CI/go-lib/$s.sh" ||
      fail "$s.sh tests a name itself, beside private_modules_refusal"
  done
}
