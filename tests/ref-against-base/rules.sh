# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# The workflow rules of ref-against-base.yml: the file as it is keeps them; a copy that asks for more
# than contents: read (at the top or in a job), reads a secret, puts ${{ }} in a run: script, drops
# persist-credentials: false from a checkout, saves the fixtures only when the command is green, or
# restores them by another key than their own (restore-keys) is red, naming the rule.
wf=.github/workflows/ref-against-base.yml
yq_=${YQ:-yq}
rules() { # $1 the workflow: one line per broken rule
  local f=$1
  [ "$("$yq_" -o=json -I=0 '.permissions' "$f")" = '{"contents":"read"}' ] || echo 'permissions is not contents: read alone'
  "$yq_" '.jobs[] | select(has("permissions")) | path | .[1]' "$f" | sed 's/.*/job & sets its own permissions/'
  grep -nE '\$\{\{[^}]*secrets' "$f" | sed 's/^/a secret is read: line /'
  "$yq_" '.jobs[].steps[] | select(.run != null and (.run | contains("${{"))) | path | .[1]' "$f" |
    sed 's/.*/job &: a run: script reads ${{ }}/'
  "$yq_" '.jobs[].steps[] | select((.uses // "") | contains("actions/checkout@")) | select(.with["persist-credentials"] != false) | path | .[1]' "$f" |
    sed 's/.*/job &: a checkout without persist-credentials: false/'
  [ -z "$("$yq_" '.jobs.run.steps[] | select((.uses // "") | contains("actions/cache/save@")) | select((.if // "") | contains("always()") | not) | path | .[1]' "$f")" ] ||
    echo 'the fixtures are saved only when the command is green'
  [ -z "$("$yq_" '.jobs.run.steps[] | select((.uses // "") | contains("actions/cache/")) | select(.with | has("restore-keys")) | path | .[1]' "$f")" ] ||
    echo 'the fixtures are restored by another key than their own'
  [ "$("$yq_" '[.jobs.run.steps[] | select((.uses // "") | contains("actions/cache/save@"))] | length' "$f")" = 1 ] || echo 'run has not one cache save'
}
mutate() { # $1 text of the file (its first place), $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
red_with() { # $1 the copy's name, $2 text of the file, $3 what it becomes, $4 what the rules say
  local said
  mutate "$2" "$3" "$1"
  said=$(rules "$work/$1")
  grep -qF -- "$4" <<<"$said" || fail "$1: want '$4' from the rules, got '${said//$'\n'/ | }'"
}
check() {
  local said
  said=$(rules "$CI/$wf")
  [ -z "$said" ] || fail "$wf breaks its rules: ${said//$'\n'/ | }"

  red_with write.yml 'permissions:
  contents: read
' 'permissions:
  contents: write
' 'permissions is not contents: read alone'
  red_with more.yml 'permissions:
  contents: read
' 'permissions:
  contents: read
  actions: write
' 'permissions is not contents: read alone'
  red_with job.yml '    name: run ${{ matrix.side }}
' '    name: run ${{ matrix.side }}
    permissions:
      pull-requests: write
' 'job run sets its own permissions'
  red_with secret.yml '          SIDE: ${{ matrix.side }}' '          SIDE: ${{ secrets.TOKEN }}' 'a secret is read'
  red_with run.yml 'bash -c "$COMMAND" 2>&1' 'bash -c "${{ inputs.command }}" 2>&1' 'job run: a run: script reads ${{ }}'
  red_with persist.yml '          ref: ${{ matrix.side == '"'ref'"' && needs.refs.outputs.ref-sha || needs.refs.outputs.base-sha }}
          persist-credentials: false' '          ref: ${{ matrix.side == '"'ref'"' && needs.refs.outputs.ref-sha || needs.refs.outputs.base-sha }}' 'job run: a checkout without persist-credentials: false'
  red_with green-only.yml "if: \${{ always() && inputs.fixtures-key != '' && steps.fixtures.outputs.cache-hit != 'true' }}" "if: \${{ inputs.fixtures-key != '' && steps.fixtures.outputs.cache-hit != 'true' }}" 'saved only when the command is green'
  red_with restore-keys.yml '          path: ${{ runner.temp }}/fixtures
' '          restore-keys: fixtures-
          path: ${{ runner.temp }}/fixtures
' 'restored by another key than their own'
}
break_file=.github/workflows/ref-against-base.yml
break_from='permissions:
  contents: read
'
break_to='permissions:
  contents: read
  pull-requests: write
'
