# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The check of the two cases that hold verdict's reads of the caller's nightly, step-nightly-vuln and
# step-nightly-jobs, which source this file. It is no case.
held() { # $1 the input, $2 the variable its script reads it from, $3 the script
  local wrong
  wrong=$(yq -o=json '.jobs.verdict.steps' "$CI/.github/workflows/go-release.yml" |
    jq -r --arg input "$1" --arg var "$2" --arg run "bash \"\$RUNNER_TEMP/birdtable-ci/go-lib/$3\"" '
      . as $steps
      | [range(length) | select($steps[.].run == $run)] as $at
      | [range(length) | select($steps[.].uses // "" | test("/actions/tree-proof$"))] as $proof
      | if ($at | length) != 1 then "has \($at | length) steps that run its script, not 1"
        else $steps[$at[0]] as $s
          | (if ($proof | length) == 1 and $at[0] > $proof[0] then empty else "does not run it after tree-proof" end),
            (if $s.if == "inputs.\($input) != \u0027\u0027" then empty else "has another if: than its own input alone" end),
            (if $s.env == {GH_TOKEN: "${{ github.token }}", REPO: "${{ github.repository }}",
                SHA: "${{ needs.guard.outputs.sha }}", ($var): "${{ inputs.\($input) }}"}
              then empty else "gives it another env:" end),
            (if ($s | keys) == ["env", "if", "name", "run"] then empty
              else "gives the step a key besides name, if, env and run, such as continue-on-error" end)
        end') || { fail "verdict's steps could not be read"; return 0; }
  [ -z "$wrong" ] || fail "verdict, $1: $(tr '\n' ';' <<<"$wrong")"
}
