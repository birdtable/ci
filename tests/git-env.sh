# shellcheck shell=bash
# Sourced by every test entry point that runs git. A GIT_* variable that names a repository, its work
# tree, its index, its objects or its config outranks `git -C <dir>` and the current folder, so a
# test's `git init` and `git commit` would act on that repository instead of the throwaway one. A git
# hook sets GIT_DIR, so tests run from one would do just that. What a test sets on purpose afterwards
# (an author, a date, GIT_CONFIG_COUNT) stays. public-text/git-env.mjs is the same list for node's tests.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG GIT_CONFIG_PARAMETERS
