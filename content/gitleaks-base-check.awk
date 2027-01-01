# content/gitleaks-base-check.awk: red unless the rules hold one allowance by path and no other, the one of
# gosum-allowance.toml. tools.sh runs it on the gitleaks-base.toml it wrote:
#
#   awk -f gitleaks-base-check.awk gosum-allowance.toml gitleaks-base.toml
#
# That allowance is admitted by its exact text: its lines one after another, whole, with nothing more in
# the entry, under the rule generic-api-key, exactly once. Any other line outside a comment that holds the
# word paths is red.
FILENAME == ARGV[1] {
	if ($0 !~ /^#/) want[++wants] = $0
	next
}
{ line[++lines] = $0 }
function admitted(at, i) {
	if (id != "id = \"generic-api-key\"" || !wants) return 0
	for (i = 1; i <= wants; i++) if (line[at + i - 1] != want[i]) return 0
	return line[at + wants] == "" || line[at + wants] ~ /^\[/
}
END {
	for (n = 1; n <= lines; n++) {
		if (line[n] == "[[rules]]") id = ""
		if (line[n] ~ /^id = /) id = line[n]
		if (admitted(n)) {
			found++
			n += wants - 1
		} else if (line[n] !~ /^#/ && line[n] ~ /paths/) {
			print "line " n " holds an allowance by path other than the checksum line's"
			bad = 1
		}
	}
	if (found != 1) {
		print "the checksum line's allowance is there " found + 0 " times under generic-api-key, not once"
		bad = 1
	}
	exit bad
}
