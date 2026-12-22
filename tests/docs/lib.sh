#!/usr/bin/env bash
# The docs suite: bash tests/run.sh docs from the repository's root. It runs the docs checks on this
# repository's own tree, where each must be green, and on small repositories it builds, where each
# refusal must be red with its message:
#
#   tests/docs/units.sh     each workflow and action names its page, and the page documents exactly
#                           its inputs and outputs (yq);
#   tests/docs/examples.sh  each example caller is a fixture, byte for byte, that passes actionlint;
#   content/links.sh        each relative link and anchor of every Markdown file resolves, offline;
#   tests/docs/weblinks.sh  each web link of the pages answers (lychee, online).
#
# The tools are named by YQ, ACTIONLINT, SHELLCHECK and LYCHEE, or found in $DOCS_TOOLS/bin, where
# standard-test's docs job puts them. A tool that is not there is a failure, never a case left out.
# Needs bash and git besides. The tree's web-link case reaches the network.
#
# shellcheck disable=SC2016 # each backtick here is a Markdown one, never a command
set -euo pipefail
cd "$(dirname "$0")/../.."
here=$PWD
# shellcheck source=/dev/null
. "$here/tests/git-env.sh"

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

tool() { # $1 env value, $2 name -> the path, or empty
  if [ -n "$1" ]; then echo "$1"
  elif [ -n "${DOCS_TOOLS:-}" ] && [ -x "$DOCS_TOOLS/bin/$2" ]; then echo "$DOCS_TOOLS/bin/$2"
  fi
}
yq=$(tool "${YQ:-}" yq)
actionlint=$(tool "${ACTIONLINT:-}" actionlint)
shellcheck=$(tool "${SHELLCHECK:-}" shellcheck)
lychee=$(tool "${LYCHEE:-}" lychee)
for t in yq actionlint shellcheck lychee; do
  [ -n "${!t}" ] && [ -x "${!t}" ] || fail "docs/tools" "no $t: name it by $(printf '%s' "$t" | tr '[:lower:]' '[:upper:]'), or put it in \$DOCS_TOOLS/bin"
done
if [ "$fails" -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi

units="$here/tests/docs/units.sh"
examples="$here/tests/docs/examples.sh"
weblinks="$here/tests/docs/weblinks.sh"
links="$here/content/links.sh"

scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
n=0

# new_repo: an empty repository in a folder of its own, its path in $r.
new_repo() {
  n=$((n + 1))
  r="$scratch/r$n"
  git init -q -b main "$r"
}
# commit: every file of $r, committed.
commit() {
  git -C "$r" add -A
  git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m c
}
# put <path> <line>...: the file at $r/<path>, its lines the arguments.
put() {
  local f="$r/$1"
  shift
  mkdir -p "$(dirname "$f")"
  printf '%s\n' "$@" >"$f"
}
# expect <case> <want exit: 0 or red> <line it must print, or empty> -- <command...>: runs the
# command in $r.
expect() {
  local name=$1 want=$2 says=$3 out status
  shift 4
  out=$(mktemp)
  set +e
  (cd "$r" && "$@") >"$out" 2>&1
  status=$?
  set -e
  if [ "$want" = 0 ] && [ "$status" != 0 ]; then
    fail "docs/$name" "exit $status, want 0: $(tail -c 600 "$out" | tr '\n' ' ')"
  elif [ "$want" = red ] && [ "$status" = 0 ]; then
    fail "docs/$name" "exit 0, want red: $(tail -c 600 "$out" | tr '\n' ' ')"
  elif [ -n "$says" ] && ! grep -qF -- "$says" "$out"; then
    fail "docs/$name" "no line holding '$says' in: $(tail -c 600 "$out" | tr '\n' ' ')"
  else
    pass "docs/$name"
  fi
  rm -f "$out"
}

# ---------------------------------------------------------------------------------------------------
# This repository's own tree: every check green.

r=$here
expect tree-units 0 "docs: units:" -- bash "$units" "$yq"
expect tree-examples 0 "docs: examples:" -- bash "$examples" "$actionlint" "$shellcheck"
expect tree-links 0 "Markdown files, offline" -- bash "$links" "$lychee"
expect tree-weblinks 0 "docs: web links of" -- bash "$weblinks" "$lychee"

# ---------------------------------------------------------------------------------------------------
# units.sh. units_repo builds a repository whose two pages document its three units exactly: a
# called workflow, an action, and an action nested in it, whose keys its page tags " (sub)". A
# workflow that is not called names SPEC.md, and its dispatch input is documented nowhere: only a
# unit's keys are compared.

units_repo() {
  new_repo
  put .github/workflows/w.yml '# w: a called workflow.' '# Its page: docs/w.md' 'on:' '  workflow_call:' \
    '    inputs:' '      a:' '        type: string' '    outputs:' '      o:' '        value: x' 'jobs: {}'
  put .github/workflows/plain.yml '# plain: a workflow no one calls.' '# Its page: SPEC.md' 'on:' '  workflow_dispatch:' \
    '    inputs:' '      d:' '        type: string' 'jobs: {}'
  put actions/act/action.yml '# act: an action.' '# Its page: docs/act.md' 'name: act' 'inputs:' '  i:' '    description: x' \
    'outputs:' '  p:' '    description: y' 'runs:' '  using: composite' '  steps: []'
  put actions/act/sub/action.yml '# act/sub: the nested action.' '# Its page: docs/act.md' 'name: sub' 'inputs:' '  s:' \
    '    description: x' 'runs:' '  using: composite' '  steps: []'
  put docs/w.md '# w' '' '## Inputs' '' '| Input | Meaning |' '|---|---|' '| `a` | x |' '' \
    '## Outputs' '' '| Output | Meaning |' '|---|---|' '| `o` | y |'
  put docs/act.md '# act' '' '## Inputs' '' '| Input | Meaning |' '|---|---|' '| `i` | x |' '| `s` (sub) | z |' '' \
    '## Outputs' '' '| Output | Meaning |' '|---|---|' '| `p` | y |' '' '## Notes' '' '| Word | Meaning |' '|---|---|' '| `q` | w |'
  put SPEC.md '# Spec'
  put README.md '# Readme'
}

units_repo
commit
expect units-green 0 "docs: units: 3 units" -- bash "$units" "$yq"

units_repo
put .github/workflows/w.yml '# w: a called workflow.' '# Its page: docs/w.md' 'on:' '  workflow_call:' \
  '    inputs:' '      a:' '        type: string' '      b:' '        type: string' '    outputs:' '      o:' '        value: x' 'jobs: {}'
commit
expect units-input-undocumented red '.github/workflows/w.yml: its input `b` is not in docs/w.md'"'"'s "## Inputs"' -- bash "$units" "$yq"

units_repo
put actions/act/action.yml '# act: an action.' '# Its page: docs/act.md' 'name: act' 'inputs:' '  i:' '    description: x' \
  'outputs:' '  p:' '    description: y' '  q:' '    description: z' 'runs:' '  using: composite' '  steps: []'
commit
# docs/act.md holds `q` under "## Notes", after "## Outputs": a section ends at the next heading.
expect units-output-undocumented red 'actions/act/action.yml: its output `q` is not in docs/act.md'"'"'s "## Outputs"' -- bash "$units" "$yq"

units_repo
printf '%s\n' '| `z` | gone |' >>"$r/docs/w.md"
commit
expect units-documented-absent red 'docs/w.md: its "## Outputs" documents `z`, which no unit naming the page has as an output' -- bash "$units" "$yq"

units_repo
put docs/act.md '# act' '' '## Inputs' '' '| Input | Meaning |' '|---|---|' '| `i` | x |' '| `s` | z |' '' \
  '## Outputs' '' '| Output | Meaning |' '|---|---|' '| `p` | y |'
commit
expect units-nested-untagged red 'actions/act/sub/action.yml: its input `s (sub)` is not in docs/act.md' -- bash "$units" "$yq"

units_repo
put actions/act/sub/action.yml '# act/sub: the nested action.' 'name: sub' 'inputs:' '  s:' '    description: x' \
  'runs:' '  using: composite' '  steps: []'
commit
expect units-no-page red "actions/act/sub/action.yml: its header names 0 pages, not one" -- bash "$units" "$yq"

units_repo
put actions/act/sub/action.yml '# act/sub: the nested action.' 'name: sub' '# Its page: docs/act.md' 'inputs:' '  s:' \
  '    description: x' 'runs:' '  using: composite' '  steps: []'
commit
# A page named below the header's first line that is not a comment is not the header's.
expect units-page-past-header red "actions/act/sub/action.yml: its header names 0 pages, not one" -- bash "$units" "$yq"

units_repo
put .github/workflows/plain.yml '# plain: a workflow no one calls. Its page: SPEC.md; and' '# Its page: docs/w.md' 'on: push' 'jobs: {}'
commit
expect units-two-pages red ".github/workflows/plain.yml: its header names 2 pages, not one" -- bash "$units" "$yq"

units_repo
put .github/workflows/plain.yml '# plain: a workflow no one calls.' '# Its page: README.md' 'on: push' 'jobs: {}'
commit
expect units-page-elsewhere red ".github/workflows/plain.yml: its page, README.md, is not docs/<page>.md or SPEC.md" -- bash "$units" "$yq"

units_repo
put .github/workflows/plain.yml '# plain: a workflow no one calls.' '# Its page: docs/none.md' 'on: push' 'jobs: {}'
commit
expect units-page-untracked red ".github/workflows/plain.yml: its page, docs/none.md, is not a file git tracks" -- bash "$units" "$yq"

new_repo
put .github/workflows/plain.yml '# plain: a workflow no one calls.' '# Its page: SPEC.md' 'on: push' 'jobs: {}'
put SPEC.md '# Spec'
commit
expect units-none red "no unit found" -- bash "$units" "$yq"

# ---------------------------------------------------------------------------------------------------
# examples.sh. examples_repo builds a repository whose one page holds one example caller, fenced as
# its fixture, beside a yaml block that is not a whole workflow and a shell block that holds "on:";
# neither of those two is an example caller.

caller=('name: p' 'on: push' 'permissions: {}' 'jobs:' '  j:' '    runs-on: ubuntu-latest' '    steps:' '      - run: echo hi')
fence='```'
examples_repo() {
  new_repo
  put tests/docs/callers/p.yml "${caller[@]}"
  put docs/p.md '# p' '' "${fence}yaml caller=tests/docs/callers/p.yml" "${caller[@]}" "$fence" '' \
    "${fence}yaml" 'key: value' "$fence" '' "${fence}sh" 'on: x' "$fence"
}

examples_repo
commit
expect examples-green 0 "docs: examples: 1 example callers" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put SPEC.md '# Spec' '' "${fence}yaml" "${caller[@]}" "$fence"
commit
expect examples-unmarked red "SPEC.md:3: this block is a whole workflow, and its fence names no fixture" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
printf '%s\n' '# one line more' >>"$r/tests/docs/callers/p.yml"
commit
expect examples-differs red "docs/p.md:3: the example is not tests/docs/callers/p.yml, byte for byte: 1 lines differ" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put tests/docs/callers/q.yml "${caller[@]}"
commit
expect examples-orphan red "tests/docs/callers/q.yml: no page's example names this fixture" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml caller=tests/docs/callers/r.yml" "${caller[@]}" "$fence"
commit
put tests/docs/callers/r.yml "${caller[@]}"
expect examples-untracked red "docs/r.md:3: the fixture, tests/docs/callers/r.yml, is not a file git tracks" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml caller=docs/p.yml" "${caller[@]}" "$fence"
commit
expect examples-bad-path red "docs/r.md:3: the fixture, docs/p.yml, is not tests/docs/callers/<name>.yml" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "- a list item:" '' "  ${fence}yaml" "  key: value" "  $fence"
commit
expect examples-indented red "docs/r.md:5: a fence is indented" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml" 'key: value'
commit
expect examples-unclosed red "docs/r.md:3: the \`\`\`yaml block is never closed" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml title=p.yml" 'key: value' "$fence"
commit
expect examples-fence-word red "docs/r.md:3: the fence says 'yaml title=p.yml'" -- bash "$examples" "$actionlint" "$shellcheck"

caller=('name: p' 'on: push' 'permissions: {}' 'jobs:' '  j:' '    steps:' '      - run: echo hi')
examples_repo
commit
expect examples-actionlint red "actionlint finds the lines above in the example callers" -- bash "$examples" "$actionlint" "$shellcheck"

# A run: block that shellcheck refuses is red: the shellcheck given reads each run: block.
caller=('name: p' 'on: push' 'permissions: {}' 'jobs:' '  j:' '    runs-on: ubuntu-latest' '    steps:' '      - run: echo $FOO_BAR')
examples_repo
commit
expect examples-shellcheck red "SC2086" -- bash "$examples" "$actionlint" "$shellcheck"

# pins: every workflow and action of birdtable/ci in a yaml block is at @main, and any other action at a
# full commit sha with a comment. A local action is left alone.
sha=0123456789abcdef0123456789abcdef01234567
caller=('name: p' 'on: push' 'permissions: {}' 'jobs:' '  w:' '    uses: birdtable/ci/.github/workflows/w.yml@main'
  '  j:' '    runs-on: ubuntu-latest' '    steps:'
  "      - uses: actions/checkout@$sha # v7.0.1" '      - uses: birdtable/ci/actions/verdict@main'
  '      - uses: ./local')
examples_repo
commit
expect examples-pinned 0 "docs: examples: 1 example callers" -- bash "$examples" "$actionlint" "$shellcheck"

caller=('name: p' 'on: push' 'permissions: {}' 'jobs:' '  j:' '    runs-on: ubuntu-latest' '    steps:'
  '      - uses: birdtable/ci/actions/verdict@my-branch')
examples_repo
commit
expect examples-pin-branch red "docs/p.md:11: uses: birdtable/ci/actions/verdict@my-branch: call birdtable/ci at @main" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml" 'steps:' "  - uses: actions/checkout@$sha" "$fence"
commit
expect examples-pin-no-comment red "docs/r.md:5: uses: actions/checkout@$sha: pin an action" -- bash "$examples" "$actionlint" "$shellcheck"

examples_repo
put docs/r.md '# r' '' "${fence}yaml" 'steps:' "  - uses: birdtable/ci/actions/verdict@$sha # main" "$fence"
commit
expect examples-pin-not-main red "docs/r.md:5: uses: birdtable/ci/actions/verdict@$sha # main: call birdtable/ci at @main" -- bash "$examples" "$actionlint" "$shellcheck"

# ---------------------------------------------------------------------------------------------------
# weblinks.sh: a web link that does not answer is red. The link is to a closed port of this machine,
# so the case is red without the network (lychee leaves out reserved names such as .invalid, which
# would be green). A repository with no page is red, never green on no input.

new_repo
put docs/a.md '# a' '' '[nowhere](http://127.0.0.1:9/nowhere)'
commit
expect weblinks-dead red "http://127.0.0.1:9/nowhere" -- bash "$weblinks" "$lychee"

new_repo
put notes/b.md '# b'
commit
expect weblinks-no-page red "no page to read" -- bash "$weblinks" "$lychee"

echo "$fails failed"
[ "$fails" = 0 ]
