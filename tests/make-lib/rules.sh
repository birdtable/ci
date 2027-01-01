# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# make-lib.yml's rules: the file as it is keeps them; a copy whose macOS rows are uncapped, whose
# target-macos is no longer target word for word, that holds a macOS runner in another job, sets a
# concurrency:, writes, keeps a checkout's credential, pins an action by tag, or whose gate drops a job,
# is red, naming the rule.
wf=.github/workflows/make-lib.yml
mutate() { # $1 text of the file, its first match replaced, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run make-lib/rules.sh WORKFLOW="$1"; }
check() {
  rules "$CI/$wf"
  want_exit 0
  want_says 'kept'

  mutate '      max-parallel: ${{ fromJSON(needs.changes.outputs.max-parallel) }}
' '' uncapped.yml
  rules uncapped.yml
  want_exit 1
  want_says "job target-macos: strategy.max-parallel is not the plan's max-parallel"

  # The last make step is target-macos's: a change to it alone leaves the copy apart from its source.
  mkdir -p "$work"
  perl -0777 -pe 's{(.*)bash "\$RUNNER_TEMP/birdtable-ci/make-lib/make.sh"}{$1bash "\$RUNNER_TEMP/birdtable-ci/make-lib/make.sh" -x}s' "$CI/$wf" >"$work/apart.yml"
  rules apart.yml
  want_exit 1
  want_says "job target-macos: its steps are not target's, word for word"

  mutate '        include: ${{ fromJSON(needs.changes.outputs.targets-by-os).other }}' \
    '        include: ${{ fromJSON(needs.changes.outputs.targets-by-os).macos }}' other.yml
  rules other.yml
  want_exit 1
  want_says "job target: its matrix is not the plan's .other rows"

  mutate '  supply-chain:
    needs: [changes]
    runs-on: ubuntu-latest' '  supply-chain:
    needs: [changes]
    runs-on: macos-latest' macos.yml
  rules macos.yml
  want_exit 1
  want_says 'job supply-chain: runs on macos-latest, not ubuntu-latest'

  mutate 'permissions:
  contents: read
' 'permissions:
  contents: read
concurrency:
  group: x
  cancel-in-progress: true
' concurrency.yml
  rules concurrency.yml
  want_exit 1
  want_says 'the file sets concurrency:'

  # A secret is read in any form: by name, by index, or whole, with or without a space after the braces.
  for read in ' secrets.TOKEN ' " secrets['TOKEN'] " ' toJSON(secrets) ' "secrets['TOKEN']" " SECRETS['TOKEN'] " ' toJSON(Secrets) ' " fromJSON('{}') || toJSON(secrets) " " format('{0}', secrets) "; do
    mutate 'permissions:
  contents: read
' "permissions:
  contents: read
env:
  X: \${{$read}}
" secret.yml
    rules secret.yml
    want_exit 1
    want_says 'a line reads a secret; make-lib takes none'
  done

  mutate '    timeout-minutes: 5
    permissions:
      contents: read' '    timeout-minutes: 5
    permissions:
      contents: write' write.yml
  rules write.yml
  want_exit 1
  want_says 'job gate: its permissions are not contents: read alone'

  mutate '          sparse-checkout: actions
          persist-credentials: false' '          sparse-checkout: actions' credential.yml
  rules credential.yml
  want_exit 1
  want_says 'job gate: step 2: a checkout keeps its credential'

  local pin
  pin=$(grep -oE -m1 'osv-scanner-action@[0-9a-f]{40}' "$CI/$wf") || fail "no pin of osv-scanner-action by a full commit in $wf"
  mutate "$pin" 'osv-scanner-action@v2.7.1' tag.yml
  rules tag.yml
  want_exit 1
  want_says 'is not pinned by a full commit'

  mutate '    needs: [changes, supply-chain, leaks, target, target-macos]' '    needs: [changes, supply-chain, target, target-macos]' gate.yml
  rules gate.yml
  want_exit 1
  want_says 'job gate: it does not need every other job'

  mutate '      - name: move the workflow out of the caller'"'"'s tree
        run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci"' '      - name: leave it' unmoved.yml
  rules unmoved.yml
  want_exit 1
  want_says 'job changes: step 3: the next step does not move .birdtable-ci under RUNNER_TEMP'
}
break_file=make-lib/rules.sh
break_from='(if $m.steps == $t.steps then empty'
break_to='(if true then empty'
