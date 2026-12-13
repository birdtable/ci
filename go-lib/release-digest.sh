#!/usr/bin/env bash
# release-digest: go-release.yml's install digests, for the runners install-digest names. Its page:
# docs/go-release.md, "Install digests". Its step is named by $1 or STEP.
#
# record, in each named install leg after install-command: the leg's install-command wrote one line
# to DIGEST_FILE (a digest of what it installed, such as sha256:<64 hex>); it must be one line of
# 1 to 200 characters from [A-Za-z0-9:_.+/=-], which is printed and put in the job summary.
# compare, in check: each runner named left that line, and every line is the same.
#
# In (environment): record: OS (the leg's runner), DIGEST_FILE. compare: INSTALL_DIGEST (a JSON list
# of runner labels, as release-settings.sh checked it), DIGESTS (a folder holding
# install-digest-<runner>/install-digest.txt for each leg that recorded one).
# Out: one line saying what it read; exit 1 on the first fault, naming the runner.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release: install digest: $*"; }
line_re='^[A-Za-z0-9:_.+/=-]{1,200}$'

# one_line prints the one line of $1 without a carriage return, or fails saying why.
one_line() {
  local f=$1 n first
  [ -f "$f" ] || { echo "wrote no digest file"; return 1; }
  n=$(tr -d '\r' <"$f" | awk 'NF' | wc -l | tr -d ' ')
  [ "$n" = 1 ] || { echo "wrote $n lines, not one"; return 1; }
  first=$(tr -d '\r' <"$f" | awk 'NF')
  [[ $first =~ $line_re ]] || { echo "wrote '$first', not 1 to 200 characters from [A-Za-z0-9:_.+/=-]"; return 1; }
  printf '%s' "$first"
}

step=${1:-${STEP:-}}
case $step in
record)
  [[ ${OS:-} =~ ^[A-Za-z0-9_.-]+$ ]] || refuse "the leg's runner '${OS:-}' is not a runner label"
  d=$(one_line "${DIGEST_FILE:-}") || refuse "$OS: install-command $d to \$DIGEST_FILE"
  echo "install digest: $OS installed $d"
  summary "install digest: $OS installed \`$d\`"
  ;;
compare)
  jq -e 'type == "array" and length >= 2 and all(.[]; type == "string" and test("^[A-Za-z0-9_.-]+$"))' \
    >/dev/null 2>&1 <<<"${INSTALL_DIGEST:-}" || refuse "install-digest '${INSTALL_DIGEST:-}' is not a list of two runners or more"
  first='' first_os=''
  summary "| runner | install digest |"
  summary "|---|---|"
  while IFS= read -r os; do
    d=$(one_line "$DIGESTS/install-digest-$os/install-digest.txt") || refuse "$os: the leg $d"
    summary "| $os | \`$d\` |"
    if [ -z "$first" ]; then
      first=$d first_os=$os
    elif [ "$d" != "$first" ]; then
      refuse "$os installed $d, and $first_os installed $first: the runners do not install the same release"
    fi
  done < <(jq -r '.[]' <<<"$INSTALL_DIGEST")
  echo "install digest: $(jq -r 'join(", ")' <<<"$INSTALL_DIGEST") each installed $first"
  ;;
*)
  refuse "release-digest.sh takes record or compare, not '$step'"
  ;;
esac
