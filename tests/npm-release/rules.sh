# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# npm-release.yml's own text: the file as it is keeps the rules below, and a copy that gives id-token: write
# at the top or to a job but publish, gives pack more than contents: read, sets up, restores or installs in
# publish, runs publish elsewhere than on ubuntu-latest or in no environment, puts a cache in pack, hands a
# token to a step after guard's or puts one in a job's own env: or the file's, by its name or by its value,
# reads a secret, or puts ${{ }} in a run: script is red, naming the rule.
wf=.github/workflows/npm-release.yml
yq_=${YQ:-yq}
rules() { # $1 the workflow: one line per broken rule
  "$yq_" -o=json -I=0 '.' "$1" | jq -r '
    def uses_all: [.steps[].uses // empty | sub("@.*"; "")];
    def cached: any(uses_all[]; test("cache")) or any(.steps[].with // {}; .cache != null and .cache != false);
    def token_read: [.. | strings] | any(test("github\\s*(\\.|\\[\\s*.)\\s*token|GITHUB_TOKEN|toJSON\\(\\s*github\\s*\\)"; "i"));
    def token_env: .env // {} | token_read or (objects | keys | any(test("TOKEN"; "i")));
    (if .permissions != {"contents": "read"} then "the top permissions are not contents: read alone" else empty end),
    (.jobs | to_entries[] | select(.key != "publish" and (.value | has("permissions"))) | "job \(.key) sets its own permissions"),
    (if (.jobs | keys) != ["guard", "pack", "publish"] then "the jobs are not guard, pack and publish" else empty end),
    (.jobs.publish
      | (if .permissions != {"contents": "read", "id-token": "write"} then "publish asks other than contents: read and id-token: write" else empty end),
        (if .environment != "${{ inputs.environment }}" then "publish does not run in the environment named" else empty end),
        (if .["runs-on"] != "ubuntu-latest" then "publish does not run on ubuntu-latest" else empty end),
        (if .if != "${{ needs.guard.outputs.publish == \u0027true\u0027 && !inputs.dry-run }}" then "publish runs when guard did not say so, or on a dry run" else empty end),
        (if .needs != ["guard", "pack"] then "publish does not wait for guard and pack" else empty end),
        (uses_all - ["actions/checkout", "actions/download-artifact"] | .[] | "publish uses \(.)"),
        (if [.steps[].run // empty] | any(test("npm |npx |curl|apt")) then "publish installs or fetches of its own" else empty end)),
    (.jobs.pack
      | (if .if != "${{ needs.guard.outputs.pack == \u0027true\u0027 }}" then "pack runs when guard did not say so" else empty end),
        (if cached then "pack has a cache" else empty end),
        (.steps[] | select((.uses // "") | startswith("actions/setup-go@")) | select(.with.cache != false) | "pack sets up Go with a cache")),
    (.jobs | to_entries[] | .key as $job | .value.steps[]
      | (select((.run // "") | contains("${{")) | "job \($job): a run: script reads ${{ }}"),
        (select((.uses // "") | startswith("actions/checkout@")) | select(.with["persist-credentials"] != false) | "job \($job): a checkout without persist-credentials: false"),
        (select($job != "guard") | select([.env // {}, .with // {}] | token_read) | "job \($job): a step is given a token"),
        (select($job != "guard") | select(.env // {} | has("GH_TOKEN")) | "job \($job): a step is given GH_TOKEN")),
    (.jobs | to_entries[] | select(.value | token_env) | "job \(.key): its own env: holds a token"),
    (if token_env then "a token is in the top env" else empty end),
    (if [.. | strings] | any(test("\\$\\{\\{[^}]*secrets")) then "a secret is read" else empty end),
    (if .on.workflow_call | has("secrets") then "it takes a secret" else empty end)'
}
copy=0
red_with() { # $1 text of the file (its first place, or the one after $4), $2 what it becomes, $3 what the rules say
  local said
  copy=$((copy + 1))
  mkdir -p "$work"
  AFTER=${4:-} FROM=$1 TO=$2 perl -0777 -ne '$a = index($_, $ENV{AFTER}); exit 1 if $a < 0;
    $i = index($_, $ENV{FROM}, $a); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$copy.yml" ||
    { fail "'$1' is not in $wf"; return; }
  said=$(rules "$work/$copy.yml")
  grep -qF -- "$3" <<<"$said" || fail "'$2': want '$3' from the rules, got '${said//$'\n'/ | }'"
}
check() {
  local said job=$'\n  pack:\n' last=$'\n  publish:\n' line='    runs-on: ubuntu-latest'
  local step=$'      - name: fetch the archives as they were uploaded\n'
  said=$(rules "$CI/$wf")
  [ -z "$said" ] || fail "$wf breaks its rules: ${said//$'\n'/ | }"

  red_with $'permissions:\n  contents: read\n' $'permissions:\n  contents: read\n  id-token: write\n' 'the top permissions are not contents: read alone'
  red_with "$line" "$line"$'\n    permissions:\n      id-token: write' 'job pack sets its own permissions' "$job"
  red_with "$line" "$line"$'\n    permissions:\n      contents: write' 'job guard sets its own permissions'
  red_with '      id-token: write' $'      id-token: write\n      packages: write' 'publish asks other than contents: read and id-token: write' "$last"
  red_with "$line" '    runs-on: self-hosted' 'publish does not run on ubuntu-latest' "$last"
  red_with $'    environment: ${{ inputs.environment }}\n' '' 'publish does not run in the environment named' "$last"
  red_with ' && !inputs.dry-run }}' ' }}' 'or on a dry run' "$last"
  red_with "$step" $'      - uses: actions/setup-node@v0\n'"$step" 'publish uses actions/setup-node' "$last"
  red_with "$step" $'      - uses: actions/cache/restore@v0\n'"$step" 'publish uses actions/cache/restore' "$last"
  red_with "$step" $'      - run: npm install -g npm\n'"$step" 'publish installs or fetches of its own' "$last"
  red_with '          cache: false' '          cache: true' 'pack sets up Go with a cache' "$job"
  red_with '          cache: false' '          check-latest: false' 'pack sets up Go with a cache' "$job"
  red_with '      - name: set up Go' $'      - uses: actions/cache@v0\n      - name: set up Go' 'pack has a cache' "$job"
  red_with '          PACK_COMMAND: ${{ inputs.pack-command }}' $'          PACK_COMMAND: ${{ inputs.pack-command }}\n          GH_TOKEN: x' 'job pack: a step is given GH_TOKEN' "$job"
  red_with '          PUBLISH_COMMAND: ${{ inputs.publish-command }}' $'          PUBLISH_COMMAND: ${{ inputs.publish-command }}\n          T: ${{ github.token }}' 'job publish: a step is given a token' "$last"
  red_with "$line" "$line"$'\n    env:\n      T: ${{ github.token }}' "job publish: its own env: holds a token" "$last"
  red_with "$line" "$line"$'\n    env:\n      GH_TOKEN: x' "job pack: its own env: holds a token" "$job"
  red_with $'\nenv:\n' $'\nenv:\n  T: ${{ GitHub[\'token\'] }}\n' 'a token is in the top env'
  red_with $'\nenv:\n' $'\nenv:\n  GH_TOKEN: x\n' 'a token is in the top env'
  red_with '" publish' '" publish ${{ inputs.tag }}' 'job publish: a run: script reads ${{ }}' "$last"
  red_with $'          persist-credentials: false\n' '' 'job publish: a checkout without persist-credentials: false' "$last"
  red_with '${{ inputs.tag }}' '${{ secrets.NPM }}' 'a secret is read'
}
break_file=.github/workflows/npm-release.yml
break_from='permissions:
  contents: read

'
break_to='permissions:
  contents: read
  id-token: write

'
