# shellcheck shell=bash
# make-lib/lib.sh: the targets setting of make-lib.yml, read one way by settings.sh (the refusal, before any
# job runs) and plan.sh (the rows that run). Its page: docs/make-lib.md, "targets".
#
# A row is {"target", "timeout", "paths", "runner"}:
#   target   a make target, or an ordered list of them, run one after another on one runner, so what one
#            leaves (coverage's export, say) is there for the next. Each is a name, [A-Za-z0-9_][A-Za-z0-9_.-]*:
#            no leading -, no =, no space, so make reads it as a target and never as an option or a variable.
#   timeout  whole minutes, 1 to 10; 10 when left out.
#   paths    globs; the row runs when a changed file matches one, as well as on any change to code.
#   runner   a GitHub-hosted label, ubuntu-*, macos-* or windows-*; ubuntu-latest when left out.

# red prints a GitHub error line and exits 1.
red() {
  echo "::error title=make-lib::$*"
  exit 1
}

# make_rows <setting>: the rows, each {name, target, check, runner, minutes, paths, macos}, on stdout, in
# the setting's order; status 1 on a setting that is not a list of rows. check is the name of the row's
# whole-tree check (target:<n>, n its place from 1), name the job's ("make <target> ..."), targets the
# list as written and target the same joined by spaces, for make.sh.
make_rows() {
  jq -c 'def str: type == "string";
    if type != "array" then error("shape") else . end
    | to_entries
    | map(.key as $i | .value
        | if type == "object" and (keys - ["paths", "runner", "target", "timeout"]) == [] and has("target")
            and (.target | str or (type == "array" and length > 0 and all(.[]; str)))
            and ((.runner // "ubuntu-latest") | str)
          then {target: (if (.target | str) then [.target] else .target end), runner: (.runner // "ubuntu-latest"),
                minutes: (.timeout // 10), paths: (.paths // []), check: "target:\($i + 1)"}
            | .name = "make " + (.target | join(" ")) | .macos = (.runner | startswith("macos-"))
            | .targets = .target | .target = (.target | join(" "))
          else error("shape") end)' <<<"$1" 2>/dev/null
}

# make_rows_refusal <setting>: why the setting is refused, on stdout, with status 1; nothing when it holds.
make_rows_refusal() {
  local rows
  rows=$(make_rows "$1") || {
    echo 'targets is not a JSON list of {"target": name or [names], "timeout": minutes, "paths": [globs], "runner": label} objects'
    return 1
  }
  jq -e 'all(.[]; .targets | all(.[]; test("\\A[A-Za-z0-9_][A-Za-z0-9_.-]*\\z")))' <<<"$rows" >/dev/null || {
    echo "targets holds a target that is not a make target's name, [A-Za-z0-9_][A-Za-z0-9_.-]*"
    return 1
  }
  jq -e 'all(.[]; .runner | test("\\A(ubuntu|macos|windows)-[a-z0-9][a-z0-9.-]*\\z"))' <<<"$rows" >/dev/null || {
    echo "targets names a runner that is not a GitHub-hosted label, ubuntu-*, macos-* or windows-*"
    return 1
  }
  jq -e 'all(.[]; .minutes | type == "number" and . == floor and . >= 1 and . <= 10)' <<<"$rows" >/dev/null || {
    echo "targets holds a timeout that is not a whole number of minutes from 1 to 10"
    return 1
  }
  jq -e 'all(.[]; .paths | type == "array" and all(.[]; type == "string" and test("\\A[^\\s[:cntrl:]]+\\z")))' <<<"$rows" >/dev/null || {
    echo "targets holds paths that are not a list of globs without spaces"
    return 1
  }
  jq -e '(map(.name + " " + .runner) | unique | length) == length' <<<"$rows" >/dev/null || {
    echo "targets names the same targets twice on one runner"
    return 1
  }
}
