# content/gitleaks-base.awk: gitleaks's own config/gitleaks.toml in, the same rules out with every
# allowance by path taken out and nothing else changed, as tools.sh writes gitleaks-base.toml, the
# defaults content/secrets.sh scans with. Lines are only deleted: the paths list of the global
# [allowlist] (its regexes and stopwords stay), and each [[rules.allowlists]] entry that holds a
# paths list, whole (an entry with condition = "AND" would allow more with its paths gone). A secret
# in an image, a lockfile, vendor/ or node_modules/ is as public as one anywhere else.
function flush() {
	if (entry != "" && !haspaths) printf "%s", entry
	entry = ""
	haspaths = 0
	inentry = 0
}
/^\[/ {
	flush()
	inglobal = ($0 == "[allowlist]")
}
/^\[\[rules\.allowlists\]\]$/ { inentry = 1 }
inentry && /^$/ {
	flush()
	print
	next
}
inentry {
	entry = entry $0 "\n"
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
{ print }
END { flush() }
