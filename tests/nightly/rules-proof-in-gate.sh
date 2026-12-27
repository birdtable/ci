# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The proof in job gate of go-nightly.yml: the file as it is keeps the rule. A copy where the caller is checked out
# before the gate has answered, where a step comes after proof, where proof or the checkout runs past a red
# gate, where proof runs a file of the caller's, or where an output reads another step is red, naming the rule.
wf=.github/workflows/go-nightly.yml
mutate() { # $1 text of the file, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne 'my $n = s/\Q$ENV{FROM}\E/$ENV{TO}/g; exit 1 unless $n == 1; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf once"
}
rules() { # $1 the copy, $2 what the rule says of it
  run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly
  want_exit 1
  want_says "job gate: $2"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # The checkout and proof, moved whole to before the step gate.
  mkdir -p "$work"
  perl -0777 -ne '/\n  gate:\n/ or exit 1; my ($head, $job) = ($`, $& . $'\'');
    $job =~ s/(      - name: check out the caller\n.*?go-lib\/proof\.sh"\n)//s or exit 1; my $moved = $1;
    $job =~ s/(      - name: gate\n)/$moved$1/ or exit 1; print $head, $job' "$CI/$wf" >"$work/early.yml" ||
    fail "the checkout and proof were not moved in $wf"
  rules early.yml 'the caller is checked out before the gate has answered'

  # A step after proof, with the caller's files in the workspace.
  mutate '      - name: report API calls
        if: always()
        env:
          JOB: gate' '      - name: more
        run: ./more.sh
      - name: report API calls
        if: always()
        env:
          JOB: gate' after.yml
  rules after.yml "a step after proof besides the API call count, with the caller's files in the workspace"

  # Past a red gate.
  mutate '        id: proof
' '        id: proof
        if: always()
' always.yml
  rules always.yml 'the step proof has another key than name, id, env and run'
  mutate "      - name: check out the caller
        if: needs.changes.outputs.full == 'true'" "      - name: check out the caller
        if: always() && needs.changes.outputs.full == 'true'" checkout.yml
  rules checkout.yml 'the checkout of the caller is not if: needs.changes.outputs.full =='

  # A file of the caller's, run beside proof.sh.
  mutate '          TREE=$([ "$FULL" != true ]' '          . ./env.sh
          TREE=$([ "$FULL" != true ]' sourced.yml
  rules sourced.yml 'the step proof runs more than proof.sh with the tree git names'

  # The outputs of other steps.
  mutate '      gate: ${{ steps.gate.outputs.gate }}' '      gate: ${{ steps.proof.outputs.gate }}' gateout.yml
  rules gateout.yml "the output gate is not the step gate's own"
  mutate '      proof-tree: ${{ steps.proof.outputs.proof-tree }}' '      proof-tree: ${{ steps.gate.outputs.proof-tree }}' treeout.yml
  rules treeout.yml "the output proof-tree is not the step proof's own"
}
break_file=go-lib/rules.sh
break_from='if (co < g) bad('
break_to='if (co < 0) bad('
