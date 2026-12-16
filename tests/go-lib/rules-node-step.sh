# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# In go-lib.yml, go-nightly.yml and go-release-proof.yml, every step that runs prepare follows, at once, a
# setup-node-npm step: id node, from go-lib's own checkout, given node-version and node-version-file, whose
# if: is the prepare step's own and a node input set. A job whose Node step is gone, moved, narrowed or
# given one input alone is red.
break_file=go-lib/rules.sh
break_from='if (prepstep && nodejobs && !(prevnode'
break_to='if (0 && !(prevnode'
mutate_one() { # $1 the workflow's name, $2 a perl regex of its text, the first match gone or replaced by $3
  mkdir -p "$work"
  FROM=$2 TO=${3:-} perl -0777 -ne 'my $n = s/$ENV{FROM}/$ENV{TO}/; exit 1 unless $n; print' \
    "$CI/.github/workflows/$1.yml" >"$work/$1.yml" || fail "mutate_one: '$2' is not in $1.yml"
}
node_step='      # Node, before prepare[^\n]*\n      - name: set up Node[^\n]*\n(        [^\n]*\n)+(?=      - name: prepare\n)'
check() {
  local w
  for w in go-lib go-nightly go-release-proof; do
    run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/$w.yml"
    want_exit 0
  done

  # One job's Node step gone, in each workflow.
  for w in go-lib go-nightly go-release-proof; do
    mutate_one "$w" "$node_step"
    run go-lib/rules.sh "WORKFLOW=$w.yml"
    want_exit 1
    want_says 'prepare runs with no setup-node-npm step just before it'
  done

  # The jobs that load packages and run prepare since #93, and the changes jobs since: each one's Node step gone.
  local j
  for j in go-lib:changes go-lib:static go-lib:gragas go-lib:deps go-lib:api go-lib:build-matrix go-nightly:changes go-nightly:deps \
    go-release-proof:build-matrix go-release-proof:api; do
    w=${j%%:*}
    mutate_one "$w" "(?s)\\n  ${j#*:}:\\n(?:(?!\\n  [a-z][a-z0-9-]*:\\n).)*?\\K$node_step"
    run go-lib/rules.sh "WORKFLOW=$w.yml"
    want_exit 1
    want_says "job ${j#*:}: prepare runs with no setup-node-npm step just before it"
  done

  # Its if: narrower than prepare's: cache-write's tools-bin dropped from it.
  mutate_one go-nightly "&& inputs.tools-bin != '' && \\(inputs\\.node-version" '&& (inputs.node-version'
  run go-lib/rules.sh WORKFLOW=go-nightly.yml
  want_exit 1
  want_says 'job cache-write: prepare runs with no setup-node-npm step just before it'

  # Given node-version-file alone dropped.
  mutate_one go-lib '          node-version-file: \$\{\{ inputs.node-version-file \}\}\n'
  run go-lib/rules.sh WORKFLOW=go-lib.yml
  want_exit 1
  want_says 'job changes: prepare runs with no setup-node-npm step just before it'

  # Another action under id node.
  mutate_one go-release-proof '_temp/birdtable-ci/actions/setup-node-npm' '_temp/birdtable-ci/actions/setup-go-lib'
  run go-lib/rules.sh WORKFLOW=go-release-proof.yml
  want_exit 1
  want_says 'prepare runs with no setup-node-npm step just before it'
}
