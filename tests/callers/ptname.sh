# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A public-text caller in a file of another name keeps that name, and its first comment line says it.
check() {
  put repo/go.mod 'module example.com/ptname'
  put repo/.github/workflows/names.yml 'name: names' 'on: [pull_request]' 'jobs:' '  public-text:' \
    '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local got
  got=$(head -n 1 "$work/repo/.github/workflows/names.yml")
  case $got in
    '# .github/workflows/names.yml: '*) ;;
    *) fail "names.yml: want a first line that names the file, got '$got'" ;;
  esac
}
# The line written with public-text.yml's name, whatever the file is called.
break_file=tools/callers/generate.mjs
break_from='`# .github/workflows/${file}: birdtable/ci'
break_to='`# .github/workflows/public-text.yml: birdtable/ci'
