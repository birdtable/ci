// Imported by every node test that runs git: it takes out of process.env, so out of each child's
// environment, every GIT_* variable that names a repository, its work tree, its index, its objects or
// its config file. tests/git-env.sh says why, and holds the same list for the shell suites.
for (const name of ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS"]) {
  delete process.env[name];
}
