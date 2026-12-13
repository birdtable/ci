#!/usr/bin/env bash
# make-lib/make.sh: one target row's run: `make <target>` for each of its targets, in order, on one
# runner, so what one target leaves is there for the next. The first that fails ends the row, since a
# later target may read what it should have left. Its page: docs/make-lib.md, "targets".
#
# In (environment): JOB (the job's name, for the messages), TARGET (the row's targets, space-separated,
# each a name settings.sh checked), run from the repository's root.
set -euo pipefail
# shellcheck source=make-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ -n "${TARGET:-}" ] || red "${JOB:-target}: the row names no target"
read -ra targets <<<"$TARGET"
for t in "${targets[@]}"; do
  [[ $t =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || red "${JOB:-target}: '$t' is not a make target's name"
done
for t in "${targets[@]}"; do
  echo "::group::make $t"
  status=0
  make "$t" || status=$?
  echo "::endgroup::"
  [ "$status" -eq 0 ] || red "${JOB:-target}: make $t exited $status: its output is in the group above"
  echo "make-lib: make $t passed"
done
