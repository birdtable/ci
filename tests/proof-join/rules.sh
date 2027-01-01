# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# The workflow rules of proof-join.yml: the file as it is keeps them, and a copy that breaks one is red, naming it. Each
# job has its own rights and no more; a token is on the three steps that read runs and on no other; the job that holds
# the rights never checks the caller out; what came is checked before the caller's checkout; and the event is checked
# first in every job.
wf=.github/workflows/proof-join.yml
yq_=${YQ:-yq}
read_() { "$yq_" -o=json -I=0 "$1" "$f"; }
# The steps of a job in order, each by the script or the action it is, and checkouts by what they check out.
order() {
  "$yq_" -o=json -I=0 ".jobs.$1.steps" "$f" | jq -r '[.[] |
    if (.uses // "") | startswith("actions/checkout@") then (if .with.repository then "ours" else "caller" end)
    elif .uses then (.uses | split("@")[0] | split("/")[1])
    else (.run | [scan("(?:go-lib|content)/([a-z-]+)[.]sh")[0]] | if length == 0 then "-" else join("+") end) end] | join(" ")'
}
want_() { [ "$2" = "$3" ] || echo "$1: want $2, got $3"; }
rules() { # $1 the workflow: one line per broken rule
  local f=$1 job
  want_ 'the events' '["workflow_call"]' "$(read_ '.on | keys')"
  want_ 'the secrets' null "$(read_ '.on.workflow_call.secrets')"
  want_ 'the jobs' '["source","fetch","join"]' "$(read_ '.jobs | keys')"
  want_ 'the rights of the file' '{"contents":"read"}' "$(read_ .permissions)"
  want_ 'the rights of source' '{"contents":"read"}' "$(read_ .jobs.source.permissions)"
  want_ 'the rights of fetch' '{"actions":"read","contents":"read","pull-requests":"read"}' "$(read_ .jobs.fetch.permissions)"
  want_ 'the rights of join' '{"contents":"read"}' "$(read_ .jobs.join.permissions)"
  want_ 'the time limits' '[10,15,15]' "$(read_ '[.jobs[]."timeout-minutes"]')"
  want_ 'the runners' '["ubuntu-latest"]' "$(read_ '[.jobs[]."runs-on"] | unique')"
  want_ 'the conditions' 0 "$(read_ '[.. | select(tag == "!!map" and (has("if") or has("continue-on-error")))] | length')"
  want_ 'the steps of source' '- ours - proof-join-event caller proof-join-source' "$(order source)"
  want_ 'the steps of fetch' '- ours - proof-join-event proof-join-run proof-join-take proof-join-unpack proof-join-again proof-join-hand upload-artifact' "$(order fetch)"
  want_ 'the steps of join' '- ours - proof-join-event download-artifact proof-join-parts caller proof-join-script artifact-fetched upload-artifact' "$(order join)"
  # A token is github.token in an env: GH_TOKEN of a step, and nowhere else in the file.
  want_ 'the steps with a token' 'proof-join-run proof-join-take proof-join-again' "$("$yq_" -o=json -I=0 '[.jobs[].steps[]]' "$f" |
    jq -r '[.[] | select(tojson | test("github[.]token|GH_TOKEN|GITHUB_TOKEN")) | (.run // "") | [scan("go-lib/([a-z-]+)[.]sh")[0]][0]] | join(" ")')"
  want_ 'the lines with a token' 3 "$(grep -cE '^          GH_TOKEN: \$\{\{ github\.token \}\}$' "$f")"
  want_ 'the lines that name a token' 3 "$(grep -vE '^ *#' "$f" | grep -cE 'github\.token|GITHUB_TOKEN|secrets|toJSON\(')"
  want_ 'the checkouts that keep a credential' 0 "$("$yq_" -o=json -I=0 '[.jobs[].steps[]]' "$f" |
    jq '[.[] | select((.uses // "") | startswith("actions/checkout@")) | select(.with["persist-credentials"] != false)] | length')"
  want_ 'the caller, checked out at' '["${{ github.sha }}"]' "$("$yq_" -o=json -I=0 '[.jobs[].steps[]]' "$f" |
    jq -c '[.[] | select((.uses // "") | startswith("actions/checkout@")) | select(.with.repository | not) | .with.ref] | unique')"
  want_ 'the run: scripts that read an expression' 0 "$(read_ '[.jobs[].steps[] | select(.run != null and (.run | contains("${{")))] | length')"
  want_ 'the actions not at a full sha' 0 "$(read_ '[.jobs[].steps[] | select(has("uses")) | select(.uses | test("^[a-z/-]+@[0-9a-f]{40}$") | not)] | length')"
  want_ 'the files, held to' '"${{ needs.fetch.outputs.sums }}"' "$(read_ '[.jobs.join.steps[].env.SUMS | select(. != null)][0]')"
  want_ 'the artifacts kept' '["proof-parts",1,true,"error"] ["proof-joined",7,true,"error"]' "$("$yq_" -o=json -I=0 '[.jobs[].steps[]]' "$f" |
    jq -r '[.[] | select((.uses // "") | startswith("actions/upload-artifact@")) | .with |
      [.name, ."retention-days", .overwrite, ."if-no-files-found"] | tojson] | join(" ")')"
}
n=0
red_with() { # $1 text of the file, its first place, $2 what it becomes, $3 what the rules say
  local said to
  n=$((n + 1))
  to=$work/broken-$n.yml
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$to" || fail "'$1' is not in $wf"
  said=$(rules "$to" 2>&1)
  grep -qF -- "$3" <<<"$said" || fail "'$1' as '$2': want '$3' from the rules, got '${said//$'\n'/ | }'"
}
step() { # $1 the name of a step: its whole text, up to the next step
  NAME=$1 perl -0777 -ne 'print $1 if /^(      - name: \Q$ENV{NAME}\E\n.*?)(?=^      (?:- name:|#)|^  \S|\z)/ms' "$CI/$wf"
}
check() {
  local said caller
  said=$(rules "$CI/$wf")
  [ -z "$said" ] || fail "$wf breaks its rules: ${said//$'\n'/ | }"
  caller=$(step 'check out the caller, with its whole history')
  [ -n "$caller" ] || fail 'the step that checks the caller out was not found'

  red_with $'on:\n  workflow_call:' $'on:\n  pull_request_target:\n  workflow_call:' 'the events'
  red_with $'permissions:\n  contents: read\n' $'permissions:\n  contents: write\n' 'the rights of the file'
  red_with $'    timeout-minutes: 10\n    permissions:\n      contents: read\n' $'    timeout-minutes: 10\n    permissions:\n      contents: read\n      actions: read\n' 'the rights of source'
  red_with 'actions: read # the runs' 'actions: write # the runs' 'the rights of fetch'
  red_with $'    needs: [fetch]\n    runs-on: ubuntu-latest\n    timeout-minutes: 15\n    permissions:\n      contents: read\n' $'    needs: [fetch]\n    runs-on: ubuntu-latest\n    timeout-minutes: 15\n    permissions:\n      contents: read\n      actions: read\n' 'the rights of join'
  red_with $'    needs: [fetch]\n' $'    needs: [fetch]\n    if: always()\n' 'the conditions'
  red_with $'    timeout-minutes: 15\n' '' 'the time limits'
  # The caller's code in the job that holds the rights; before the files were checked; and the event unread.
  red_with "$(step 'the run that proves the commit')" "$caller"$'\n'"$(step 'the run that proves the commit')" 'the steps of fetch'
  red_with "$(step 'fetch the files')" "$caller"$'\n'"$(step 'fetch the files')" 'the steps of join'
  red_with "$(step 'the files, held to the sums')" '' 'the steps of join'
  red_with "$(step 'the run once more, still the same and green')" '' 'the steps of fetch'
  red_with "$(step 'not a pull request')" '' 'the steps of source'
  # A token where an archive is opened, and where the caller's script runs.
  red_with $'the one file of each archive\n        env:\n' $'the one file of each archive\n        env:\n          GH_TOKEN: ${{ github.token }}\n' 'the steps with a token'
  red_with '          JOIN_SCRIPT: ' $'          TOKEN: ${{ github.token }}\n          JOIN_SCRIPT: ' 'the lines that name a token'
  red_with $'  GIT_HTTP_LOW_SPEED_TIME: 60\n' $'  GIT_HTTP_LOW_SPEED_TIME: 60\n  GH_TOKEN: ${{ github.token }}\n' 'the lines that name a token'
  red_with $'          persist-credentials: false\n' '' 'the checkouts that keep a credential'
  red_with 'ref: ${{ github.sha }}' 'ref: ${{ needs.source.outputs.source }}' 'the caller, checked out at'
  red_with 'proof-join-source.sh"' 'proof-join-source.sh" ${{ inputs.source-script }}' 'the run: scripts that read an expression'
  red_with 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1' 'actions/checkout@v7' 'the actions not at a full sha'
  red_with 'SUMS: ${{ needs.fetch.outputs.sums }}' 'SUMS: ${{ inputs.proofs }}' 'the files, held to'
  red_with 'retention-days: 7' 'retention-days: 90' 'the artifacts kept'
}
break_file=.github/workflows/proof-join.yml
break_from='      pull-requests: read # which pull request made the commit'
break_to='      pull-requests: write'
