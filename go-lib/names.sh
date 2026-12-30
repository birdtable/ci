# shellcheck shell=bash disable=SC2016,SC2034
# How a run that holds output back shows a name from go test's events (docs/go-lib.md, "What a hunt
# shows"): jq definitions, for test.sh, deadline.sh and actions/test-counts/run.sh. pkg: a package, when
# its name, the part before the first space, has the shape of an import path. ident: a test of a held
# package, by its top-level name when that is an identifier. Anything else is ?.
name_defs='
  def pkg: tostring | (split(" ")[0] // "") | if . == "" or test("[^A-Za-z0-9._~/+-]") then "?" else . end;
  def ident: tostring | (split("/")[0] // "") | if . == "" or test("^[0-9]|[^A-Za-z0-9_]") then "?" else . end;
'
