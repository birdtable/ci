# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each job's first step refuses a commit it cannot name: run as go-lib.yml holds it (the changes job's
# copy), it is red on another repository or a sha that is not a full one, and prints the commit
# otherwise; and rules.sh is red on a job whose copy no longer refuses, so every copy holds the refusal.
step() { # the changes job's first step's run: block, from the copy's go-lib.yml
  awk '/- name: name go-lib.s own commit/ { f = 1 } f && /^        run: \|/ { r = 1; next }
    r { if ($0 ~ /^          /) print substr($0, 11); else exit }' "$CI/.github/workflows/go-lib.yml"
}
run_step() { # $@ NAME=value: runs the step as a job would, its log and outputs where the want_* read
  mkdir -p "$work" "$out_dir"
  : >"$out_dir/output"
  rm -f "$out_dir"/o.*
  step >"$work/step.sh"
  status=0
  (cd "$work" && env -i PATH="$PATH" GITHUB_OUTPUT="$out_dir/output" GITHUB_ENV="$out_dir/env" "$@" \
    bash "$work/step.sh") >"$out_dir/log" 2>&1 || status=$?
}
sha=0123456789abcdef0123456789abcdef01234567
check() {
  run_step WORKFLOW_REPOSITORY=someone/ci "WORKFLOW_SHA=$sha"
  want_exit 1
  want_says "go-lib cannot name its own commit: job.workflow_repository is 'someone/ci' and job.workflow_sha is '$sha'"
  run_step WORKFLOW_REPOSITORY=birdtable/ci WORKFLOW_SHA=main
  want_exit 1
  want_says "go-lib cannot name its own commit: job.workflow_repository is 'birdtable/ci' and job.workflow_sha is 'main'"
  run_step WORKFLOW_REPOSITORY=birdtable/ci "WORKFLOW_SHA=$sha"
  want_exit 0
  want_says "birdtable/ci at $sha"

  mkdir -p "$work"
  perl -0777 -pe 's/(            echo "::error title=go-lib::go-lib cannot name its own commit: [^\n]*\n)            exit 1\n(          fi\n          echo "birdtable\/ci at \$WORKFLOW_SHA"\n          echo "JOB_START)/$1$2/ or exit 1' \
    "$CI/.github/workflows/go-lib.yml" >"$work/noexit.yml" || fail "the unit job's refusal is not in go-lib.yml"
  run go-lib/rules.sh WORKFLOW=noexit.yml
  want_exit 1
  want_says 'job unit: its first step does not refuse a commit it cannot name'
}
break_file=go-lib/rules.sh
break_from='    if (!refuses[j] || !exits[j]) bad('
break_to='    if (0) bad('
