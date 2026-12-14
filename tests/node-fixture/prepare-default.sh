#!/usr/bin/env bash
# The canary's go-lib-node-default prepare: with neither node-version nor node-version-file set, go-lib
# sets up no Node, so the node on PATH, if any, is the runner image's, not actions/setup-node's.
set -euo pipefail
node=$(command -v node || true)
echo "prepare: node ${node:-none}${node:+ $(node --version)}"
case $node in "$RUNNER_TOOL_CACHE"/*) echo "::error title=node-fixture::node is $node, actions/setup-node's, though no node input is set"; exit 1 ;; esac
