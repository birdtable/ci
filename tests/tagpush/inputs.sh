# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push-inputs.sh: a plain task list, records and a source pass, and the source defaults to
# github.sha; no task, a task name that is not plain, a records path that leaves the repository (..,
# absolute, .git, a trailing slash, a backslash, a dash first, twice), a source that is not a full
# sha and a records pull request with no title are each refused, naming the input.
sha=0123456789abcdef0123456789abcdef01234567
inputs() { run go-lib/tag-push-inputs.sh "$@"; }
check() {
  inputs "TASKS=build
release-tag
go-analyzers:tag" "RECORDS=records/a.json
docs/b.md" DEFAULT_SOURCE=$sha 'PR_TITLE=Release records'
  want_exit 0
  want_out source $sha
  want_out records-count 2
  inputs TASKS=release RECORDS= DEFAULT_SOURCE=$sha
  want_exit 0
  want_out records-count 0
  inputs TASKS=release SOURCE_INPUT=fedcba9876543210fedcba9876543210fedcba98 DEFAULT_SOURCE=$sha
  want_exit 0
  want_out source fedcba9876543210fedcba9876543210fedcba98

  inputs TASKS= DEFAULT_SOURCE=$sha
  want_exit 1
  want_says 'tasks names no task'
  inputs 'TASKS=release; rm -rf /' DEFAULT_SOURCE=$sha
  want_exit 1
  want_says 'is not a task name'
  inputs 'TASKS=-x' DEFAULT_SOURCE=$sha
  want_exit 1
  want_says 'is not a task name'

  inputs TASKS=release "VERIFY_TASKS=ok
bad name" DEFAULT_SOURCE=$sha
  want_exit 1
  want_says "the task 'bad name' of verify-tasks is not a task name"
  inputs TASKS=release "VERIFY_TASKS=check
ci:verify" DEFAULT_SOURCE=$sha
  want_exit 0

  for r in ../x a/../../b /etc/passwd .git/config a/.git/x records/ 'a\b' -x 'a b' ./a a//b; do
    inputs TASKS=release "RECORDS=$r" DEFAULT_SOURCE=$sha 'PR_TITLE=t'
    want_exit 1
    want_says "the records path '$r' is not a path inside the repository"
  done
  inputs TASKS=release 'RECORDS=a
a' DEFAULT_SOURCE=$sha PR_TITLE=t
  want_exit 1
  want_says "the records path 'a' is named twice"

  inputs TASKS=release 'RECORDS_TAG=v[0-9]*/a-b_c.d+?' DEFAULT_SOURCE=$sha
  want_exit 0
  long=$(printf '%0101d' 0)
  for t in 'v*
::error::x' 'vé*' 'v{1}' "$long"; do
    inputs TASKS=release "RECORDS_TAG=$t" DEFAULT_SOURCE=$sha
    want_exit 1
    want_says 'records-tag is not one line of at most 100 characters'
    ! grep -qF -- "$t" "$out_dir/log" || [[ $t == *$'\n'* ]] || fail 'the refusal prints the value'
    ! grep -qF -- '::error::x' "$out_dir/log" || fail 'the refusal prints the value'
  done

  for s in main v1.2.3 0123456789ABCDEF0123456789ABCDEF01234567 0123456; do
    inputs TASKS=release "SOURCE_INPUT=$s" DEFAULT_SOURCE=$sha
    want_exit 1
    want_says "source is '$s', not a full commit sha"
  done
  inputs TASKS=release RECORDS=a DEFAULT_SOURCE=$sha PR_TITLE=
  want_exit 1
  want_says 'pr-title is empty'
  inputs TASKS=release RECORDS=a DEFAULT_SOURCE=$sha 'PR_TITLE=one
two'
  want_exit 1
  want_says 'pr-title holds a control character or a line break'
}
break_file=go-lib/tag-push-lib.sh
break_from="'' | . | .. | .[gG][iI][tT]) return 1 ;;"
break_to="'' | . | .[gG][iI][tT]) return 1 ;;"
