# content/gitleaks-base.awk: gitleaks's own config/gitleaks.toml in, the same rules out with every
# allowance by path taken out, one narrow allowance put in, and nothing else changed, as tools.sh writes
# gitleaks-base.toml, the defaults content/secrets.sh scans with:
#
#   awk -f gitleaks-base.awk gosum-allowance.toml gitleaks-default.toml
#
# Taken out: the paths list of the global [allowlist] (its regexes and stopwords stay), and each
# [[rules.allowlists]] entry that holds a paths list, whole (an entry with condition = "AND" would allow
# more with its paths gone). A secret in an image, a lockfile, vendor/ or node_modules/ is as public as one
# anywhere else. Put in: the lines of gosum-allowance.toml that are no comment, before the first
# allowance of the rule generic-api-key. It is red, and writes no rules, unless that rule is there exactly
# once and has an allowance to put them before.
function emit(text) { out[++lines] = text }
function flush() {
	if (entry != "" && !haspaths) emit(entry)
	entry = ""
	haspaths = 0
	inentry = 0
}
FILENAME == ARGV[1] {
	if ($0 !~ /^#/) allowance = allowance (allowance == "" ? "" : "\n") $0
	next
}
/^\[/ {
	flush()
	inglobal = ($0 == "[allowlist]")
}
/^\[\[rules\]\]$/ { ingeneric = 0 }
/^id = "generic-api-key"$/ {
	ingeneric = 1
	generics++
}
/^\[\[rules\.allowlists\]\]$/ {
	inentry = 1
	if (ingeneric) {
		emit(allowance)
		ingeneric = 0
		put++
	}
}
inentry && /^$/ {
	flush()
	emit("")
	next
}
inentry {
	entry = entry (entry == "" ? "" : "\n") $0
	if ($0 ~ /^paths = \[/) haspaths = 1
	next
}
inglobal && /^paths = \[/ {
	skipping = 1
	next
}
skipping {
	if ($0 == "]") skipping = 0
	next
}
{ emit($0) }
END {
	flush()
	if (allowance == "" || generics != 1 || put != 1) {
		print "gitleaks-base.awk: the rule generic-api-key is there " generics + 0 " times, with a place for the checksum line's allowance " put + 0 " times, not once each: no rules written" >"/dev/stderr"
		exit 1
	}
	for (i = 1; i <= lines; i++) print out[i]
}
