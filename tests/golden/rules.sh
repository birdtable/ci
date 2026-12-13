# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# The workflow rules of go-golden-update.yml, which hold what a workflow that writes goldens by hand must
# keep: the file as it is keeps them; a copy that sets concurrency, asks to write (at the top, or a job's
# own permissions), reads a secret, puts ${{ }} in a run: script (a one-line run and a block), gives
# setup-go a cache, drops persist-credentials from a checkout or checks the caller out at another commit
# than the branch head the script resolved, runs git push, lets the changed-goldens step or the upload
# skip a failed test or an empty upload, adds a second job, leaves go-lib's own checkout in the caller's
# tree or at another commit than job.workflow_sha, or has no pointer to its page in its header is red,
# naming the rule.
wf=.github/workflows/go-golden-update.yml
mutate() { # $1 text of the file (its first place), $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-golden-update; }
red_with() { # $1 the copy's name, $2 text of the file, $3 what it becomes, $4 what the log says
  mutate "$2" "$3" "$1"
  rules "$1"
  want_exit 1
  want_says "$4"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  red_with concurrency.yml 'defaults:
  run:' 'concurrency:
  group: golden
defaults:
  run:' 'concurrency: is set; a called workflow sets none'
  red_with write.yml 'permissions:
  contents: read
' 'permissions:
  contents: write
' 'a write permission; the token reads and never writes'
  red_with actions.yml 'permissions:
  contents: read
' 'permissions:
  contents: read
  actions: read
' 'permissions holds more than contents: read'
  red_with job-write.yml '    runs-on: ubuntu-latest
' '    runs-on: ubuntu-latest
    permissions:
      contents: write
' 'a job sets its own permissions'
  red_with secret.yml '          HEAD_SHA: ${{ steps.head.outputs.sha }}' '          HEAD_SHA: ${{ secrets.TOKEN }}' 'a secret is read; go-lib asks for none'
  red_with secret-whole.yml '          HEAD_SHA: ${{ steps.head.outputs.sha }}' '          HEAD_SHA: ${{ toJSON(secrets) }}' 'secrets read by index or whole'

  red_with run-line.yml 'run: ./"$PREPARE"' 'run: ./${{ inputs.prepare }}' 'job update: a run: script reads ${{ }}; an input reaches it through env:'
  red_with run-block.yml '          echo "birdtable/ci at $WORKFLOW_SHA"' '          echo "birdtable/ci at $WORKFLOW_SHA ${{ inputs.branch }}"' 'job update: a run: script reads ${{ }}'

  red_with go-cache.yml '          cache: false' '          cache: true' 'job update: setup-go is not given cache: false'
  red_with persist.yml '          ref: ${{ steps.head.outputs.sha }}
          persist-credentials: false' '          ref: ${{ steps.head.outputs.sha }}' 'a checkout without persist-credentials: false'
  red_with ref.yml '          ref: ${{ steps.head.outputs.sha }}' '          ref: ${{ inputs.branch }}' 'job update: checks the caller out at another commit than steps.head.outputs.sha'
  red_with push.yml '      - name: go test -update' '      - name: push
        run: git push origin HEAD
      - name: go test -update' 'git push; the golden update pushes nothing'

  red_with changed-if.yml "        if: \${{ !cancelled() && steps.tree.outcome == 'success' }}
        env:
          OUT:" "        if: \${{ steps.tree.outcome == 'success' }}
        env:
          OUT:" 'job update: the changed-goldens step does not run if: !cancelled()'
  red_with upload-if.yml "        if: \${{ !cancelled() && steps.tree.outcome == 'success' }}
        with:" "        if: \${{ steps.tree.outcome == 'success' }}
        with:" 'job update: the upload does not run if: !cancelled() with if-no-files-found: error'
  red_with upload-files.yml 'if-no-files-found: error' 'if-no-files-found: warn' 'job update: the upload does not run if: !cancelled() with if-no-files-found: error'

  red_with second-job.yml 'retention-days: 7' 'retention-days: 7
  other:
    runs-on: ubuntu-latest
    steps:
      - run: echo hi' 'job other: go-golden-update.yml has one job, update'

  red_with moved.yml '        run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci"' '        run: echo kept' "does not move it out of the caller"
  red_with ci-ref.yml '          ref: ${{ job.workflow_sha }}' '          ref: main' 'go-lib is checked out at another commit than job.workflow_sha'
  red_with first.yml '          echo "birdtable/ci at $WORKFLOW_SHA"' '          echo "go-lib"' 'its first step does not print birdtable/ci at its commit'
  red_with header.yml '# docs/go-golden-update.md, with' '# docs/go-golden.md, with' 'the header does not point to docs/go-golden-update.md'
}
break_file=go-lib/rules.sh
break_from='if (gd && upstep &&'
break_to='if (0 && upstep &&'
