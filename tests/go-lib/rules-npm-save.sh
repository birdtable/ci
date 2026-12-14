# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The one cache save go-lib.yml makes: npm's, from setup-node-npm (steps.node), on a push of the caller's
# default branch in its own run, when the entry read was not the key's own. A save on any other run, of
# another path or key, from a steps.node that is not setup-node-npm, or with its if: widened by || or a ! is
# red.
mutate_all() { # $1 text of go-lib.yml (each place), $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne 'my $n = s/\Q$ENV{FROM}\E/$ENV{TO}/g; exit 1 unless $n; print' \
    "$CI/.github/workflows/go-lib.yml" >"$work/$3" || fail "mutate_all: '$1' is not in go-lib.yml"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  # On a pull request too: the push condition gone.
  mutate_all "&& github.event_name == 'push' &&" '&&' any-event.yml
  run go-lib/rules.sh WORKFLOW=any-event.yml
  want_exit 1
  want_says "job unit: npm's cache is saved on another run than a push of the caller's default branch"

  # Widened with ||.
  mutate_all "&& inputs.target-repository == '' &&" "&& inputs.target-repository == '' || true &&" widened.yml
  run go-lib/rules.sh WORKFLOW=widened.yml
  want_exit 1
  want_says "npm's cache is saved on another run than a push"

  # steps.node is another action: its path output is not npm's cache.
  mutate_all '_temp/birdtable-ci/actions/setup-node-npm # zizmor' '_temp/birdtable-ci/actions/setup-go-lib # zizmor' other-node.yml
  run go-lib/rules.sh WORKFLOW=other-node.yml
  want_exit 1
  want_says "job unit: npm's cache is saved from steps.node, which is not the job's actions/setup-node-npm"

  # Another key: the Go cache's folders under npm's name.
  mutate_all '          key: ${{ steps.node.outputs.key }}' '          key: ${{ steps.node.outputs.key }}-x' key.yml
  run go-lib/rules.sh WORKFLOW=key.yml
  want_exit 1
  want_says 'a cache save; the call reads the cache and never writes it, but for the npm cache of setup-node-npm'

  mutate_all '          path: ${{ steps.node.outputs.path }}' '          path: ~/go/pkg/mod' path.yml
  run go-lib/rules.sh WORKFLOW=path.yml
  want_exit 1
  want_says 'a cache save; the call reads the cache and never writes it, but for the npm cache of setup-node-npm'
}
break_file=go-lib/rules.sh
break_from='  if (!npmsave) return'
break_to='  return'
