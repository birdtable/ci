#!/usr/bin/env bash
# The canary's extra-check that makes the same folder and names no artifact: nothing of it is uploaded.
set -euo pipefail
bash "$(dirname "$0")/canary-artifact.sh"
