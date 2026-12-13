# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules for tag-push.yml, go-lib/rules.sh: the file as it is keeps them; a copy with a
# concurrency group, a write on job make, a third write on push, the token given to the tasks or to an
# action, a ${{ }} in a run: script, a job without the event refusal, a changed needs or if: (verify's too), or the push
# script run in another job is red, naming the rule.
mutate() { # $1 text of tag-push.yml, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/.github/workflows/tag-push.yml" >"$work/$3" ||
    fail "mutate: '$1' is not in tag-push.yml"
}
red() { # $1 the copy, $2 the line the rule says
  run go-lib/rules.sh "WORKFLOW=$work/$1" PROFILE=tag-push
  want_exit 1
  want_says "$2"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/tag-push.yml"
  want_exit 0

  mutate $'  push:\n    needs: [make]' $'  push:\n    concurrency: x\n    needs: [make]' c.yml
  red c.yml 'concurrency: is set; a called workflow sets none'

  mutate $'  make:\n' $'  make:\n    permissions:\n      contents: write\n' w.yml
  red w.yml 'job make: sets its own permissions; push and records-pr alone do'

  mutate $'    permissions:\n      contents: write\n    outputs:\n      tags:' $'    permissions:\n      contents: write\n      pull-requests: write\n    outputs:\n      tags:' p.yml
  red p.yml 'job push: permissions holds more than contents: write'

  mutate $'      contents: write\n      pull-requests: write' $'      contents: write\n      pull-requests: write\n      actions: write' a.yml
  red a.yml 'a write permission; the token reads and never writes'

  mutate $'          TASKS: ${{ inputs.tasks }}\n' $'          TASKS: ${{ inputs.tasks }}\n          GH_TOKEN: ${{ github.token }}\n' t.yml
  red t.yml 'github.token is read other than as GH_TOKEN in push or records-pr'

  mutate $'          GH_TOKEN: ${{ github.token }}\n          SOURCE: ${{ needs.make.outputs.source }}\n          TAGS:' $'          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}\n          SOURCE: ${{ needs.make.outputs.source }}\n          TAGS:' s.yml
  red s.yml 'a secret is read'

  mutate $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-tasks.sh"' $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-tasks.sh" ${{ inputs.tasks }}' r.yml
  red r.yml 'a run: script reads ${{ }}'

  mutate $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-push.sh" push' $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-tasks.sh"' k.yml
  red k.yml 'job push: runs tag-push-tasks.sh; make alone does'

  mutate $'  push:\n    needs: [make]' $'  push:\n    needs: []' n.yml
  red n.yml 'job push: needs is not [make]'

  mutate "needs.push.result == 'success' && " '' i.yml
  red i.yml 'job records-pr: if: is not'

  mutate $'    permissions:\n      contents: write\n      pull-requests: write' $'    permissions:\n      contents: write' q.yml
  red q.yml 'job records-pr: permissions is not contents: write and pull-requests: write'

  mutate $'          EVENT_NAME: ${{ github.event_name }}\n        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-event.sh"' $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-event.sh"' e.yml
  red e.yml 'does not run tag-push-event.sh with EVENT_NAME'

  mutate $'permissions:\n  contents: read\n' $'permissions:\n  contents: read\n  pull-requests: read\n' h.yml
  red h.yml 'permissions holds more than contents: read'

  mutate $'  verify:\n    needs: [make, push]' $'  verify:\n    permissions:\n      contents: write\n    needs: [make, push]' vw.yml
  red vw.yml 'job verify: sets its own permissions; push and records-pr alone do'
  red vw.yml 'a write permission; the token reads and never writes'

  mutate $'          TASKS: ${{ inputs.verify-tasks }}\n' $'          TASKS: ${{ inputs.verify-tasks }}\n          GH_TOKEN: ${{ github.token }}\n' vt.yml
  red vt.yml 'github.token is read other than as GH_TOKEN in push or records-pr'

  mutate $'  verify:\n    needs: [make, push]' $'  verify:\n    needs: [make]' vn.yml
  red vn.yml 'job verify: needs is not [make, push]'

  mutate " && inputs.verify-tasks != ''" '' vi.yml
  red vi.yml 'job verify: if: is not'

  mutate $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-verify.sh"' $'        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/tag-push-push.sh" push' vk.yml
  red vk.yml 'job verify: runs tag-push-push.sh; push alone does'
}
break_file=go-lib/rules.sh
break_from='if (index(code, "github.token")) {'
break_to='if (index(code, "github.tokenx")) {'
