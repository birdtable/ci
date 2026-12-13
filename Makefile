# The make targets of the canary's make-lib-workflow job, which calls this head's make-lib.yml on this
# repository as a repository built with make calls it. Nothing here builds birdtable/ci: its checks
# are standard-test's. Its page: docs/canary.md.

.PHONY: make-lib-suite canary-first canary-second

# make-lib's own scripts, run through make-lib's own target job.
make-lib-suite:
	bash tests/run.sh make-lib

# One row of two targets: the second finds what the first left, so they ran in order, on one runner.
canary-first:
	echo first >"$${RUNNER_TEMP:?}/make-lib-canary"

canary-second:
	test "$$(cat "$${RUNNER_TEMP:?}/make-lib-canary")" = first
