# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-node-npm's version (version.sh): one of node-version and node-version-file. node-version is a
# release, 24 to 24.11.1, never a range, an alias or a v; node-version-file a regular file git tracks
# inside the repository, a link or a folder refused, whose first word is such a release (a v allowed, and
# dropped). The release goes out as version, the one actions/setup-node is given.
break_file=actions/setup-node-npm/version.sh
break_from='case $mode in 100644 | 100755) ;; *) red'
break_to='case $mode in *) ;; 100644) red'
check() {
  put .nvmrc v24.11.1
  put .node-version '' '  24  # the major'
  put empty ''
  put words 'lts/iron'
  put dir/.nvmrc 24
  put swapped 24
  commit_work 'the files' >/dev/null
  put untracked 24
  in_work ln -s .nvmrc link
  in_work git add link
  in_work rm swapped
  in_work ln -s /etc/hosts swapped

  run actions/setup-node-npm/version.sh NODE_VERSION=24
  want_exit 0
  want_out version 24
  run actions/setup-node-npm/version.sh NODE_VERSION=24.11.1
  want_exit 0
  want_out version 24.11.1
  run actions/setup-node-npm/version.sh NODE_VERSION_FILE=.nvmrc
  want_exit 0
  want_out version 24.11.1
  want_says 'setup-node-npm: Node v24.11.1, from .nvmrc'
  run actions/setup-node-npm/version.sh NODE_VERSION_FILE=.node-version
  want_exit 0
  want_out version 24

  run actions/setup-node-npm/version.sh
  want_exit 1
  want_says 'neither node-version nor node-version-file is set'
  run actions/setup-node-npm/version.sh NODE_VERSION=24 NODE_VERSION_FILE=.nvmrc
  want_exit 1
  want_says 'node-version and node-version-file are both set: set one'
  local v
  for v in v24 'lts/*' latest 24.x '^24' '24 ' 24.1.2.3 node; do
    run actions/setup-node-npm/version.sh "NODE_VERSION=$v"
    want_exit 1
    want_says "node-version is '$v', which is not a release"
  done
  for v in /etc/hostname ../.nvmrc dir/../../x .. dir/..; do
    run actions/setup-node-npm/version.sh "NODE_VERSION_FILE=$v"
    want_exit 1
    want_says "node-version-file, $v, is not a path inside the repository"
  done
  for v in untracked link dir missing; do
    run actions/setup-node-npm/version.sh "NODE_VERSION_FILE=$v"
    want_exit 1
    want_says "node-version-file, $v, is not a regular file git tracks in the repository"
  done
  run actions/setup-node-npm/version.sh NODE_VERSION_FILE=swapped
  want_exit 1
  want_says "node-version-file, swapped, is not a regular file in the checkout"
  for v in empty words; do
    run actions/setup-node-npm/version.sh "NODE_VERSION_FILE=$v"
    want_exit 1
    want_says "node-version-file, $v, holds no release such as 24 or 24.11.1 on its first line"
  done
}
