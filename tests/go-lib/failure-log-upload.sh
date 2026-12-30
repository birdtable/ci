# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A failed test job's events are uploaded only when settings kept days for them, and settings reads the
# repository's own visibility (the canary's seam in birdtable/ci alone): so a public repository's run,
# which serves its artifacts to anyone, uploads none. Every upload of go-lib-test.json is gated so, and
# kept those days. go-lib.yml as it is says so.
check() {
  local wf=$CI/.github/workflows/go-lib.yml uploads gated kept
  grep -qxF "          VISIBILITY: \${{ github.repository == 'birdtable/ci' && inputs.canary-visibility || github.event.repository.visibility }}" "$wf" ||
    fail "settings does not read the repository's own visibility"
  grep -qxF '      failure-log-days: ${{ steps.settings.outputs.failure-log-days }}' "$wf" ||
    fail "changes does not hand on settings' failure-log-days"
  uploads=$(grep -cxF '          path: ${{ runner.temp }}/go-lib-test.json' "$wf")
  gated=$(grep -cxF "        if: failure() && needs.changes.outputs.failure-log-days != '0'" "$wf")
  # The hunt's one is gated on the visibility too: its events hold what its log holds back.
  hunt=$(grep -cxF "        if: failure() && needs.changes.outputs.failure-log-days != '0' && contains(fromJSON('[\"private\",\"internal\"]'), github.event.repository.visibility)" "$wf")
  [ "$hunt" = 1 ] || fail "want the hunt's upload in a private or internal repository alone, got $hunt"
  gated=$((gated + hunt))
  kept=$(grep -cxF '          retention-days: ${{ needs.changes.outputs.failure-log-days }}' "$wf")
  [ "$uploads" = 6 ] || fail "want 6 uploads of the test events (unit, os-leg, os-report, race, live, hunt), got $uploads"
  [ "$gated" = "$uploads" ] || fail "$uploads uploads of the test events, $gated gated on failure-log-days"
  [ "$kept" = "$uploads" ] || fail "$uploads uploads of the test events, $kept kept failure-log-days"
}
break_file=.github/workflows/go-lib.yml
break_from="VISIBILITY: \${{ github.repository == 'birdtable/ci' && inputs.canary-visibility || github.event.repository.visibility }}"
break_to='VISIBILITY: private'
