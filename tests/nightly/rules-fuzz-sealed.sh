# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The rule of the sealed inputs, on a copy with a key of the right form: green as it is. Red, naming the rule,
# for a step or an upload with a word changed, moved or given a key.
# shellcheck source=tests/nightly/rules-fuzz-common.sh
. "$suite_dir/rules-fuzz-common.sh"
check() {
  local steps='the steps that seal and upload the failing inputs are not, word for word, the two after the failing inputs'
  fresh
  rules
  want_exit 0

  mutate $wf " && github.repository_owner_id == '342701058'" '' "$steps"
  mutate $wf "failed-targets != '' && github.event.repository.visibility == 'public'" "failed-targets != ''" "$steps"
  mutate $wf '/fuzz-sealed/fuzz-inputs.age' '/fuzz-sealed/' "$steps"
  mutate $wf '          retention-days: 14' '          retention-days: 90' "$steps"
  mutate $wf '          FAILED_TARGETS: ${{ steps.fuzz' '          RECIPIENT: ${{ inputs.prepare }}
          FAILED_TARGETS: ${{ steps.fuzz' "$steps"
  mutate $wf '      - name: the failing inputs' '      - name: a key
        run: cp key.txt "$RUNNER_TEMP/birdtable-ci/go-lib/fuzz-recipient.txt"
      - name: the failing inputs' "3 lines name fuzz-seal, fuzz-sealed or fuzz-recipient, want the 2 of job fuzz's two steps"
}
break_file=go-lib/rules.sh
break_from='[ "$n" = 2 ] || { echo "rules: $f:${at:-1}: $n lines'
break_to='[ "$n" != 0 ] || { echo "rules: $f:${at:-1}: $n lines'
