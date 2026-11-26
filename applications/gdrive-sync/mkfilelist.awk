# Build the list of files to put on the reader (one path per line, for rclone --files-from).
# Usage: awk -f mkfilelist.awk blacklist.csv listing.tsv > files.txt
#   blacklist.csv: Google Sheet export; any Drive link in any cell (file or folder) is blacklisted
#   listing.tsv:   rclone lsf -R --format ip --separator TAB (folders end with "/")
# Rules: skip blacklisted files and everything under blacklisted folders;
#        skip a PDF when an EPUB with the same normalised name is in the same folder.
# POSIX awk only: runs on the PocketBook busybox.

function key(p) {
	p = tolower(p)
	sub(/\.[^.\/]*$/, "", p)       # extension
	sub(/_v2$/, "", p)             # "..._V2.epub" next to "....pdf"
	sub(/ \([0-9]+\)$/, "", p)     # "name (1).epub"
	return p
}

FILENAME == ARGV[1] {   # not FNR==NR: breaks when the blacklist is empty
	line = $0
	while (match(line, /(\/d\/|\/folders\/|[?&]id=)[-_A-Za-z0-9]+/)) {
		id = substr(line, RSTART, RLENGTH)
		sub(/^.*(\/d\/|\/folders\/|id=)/, "", id)
		black[id] = 1
		line = substr(line, RSTART + RLENGTH)
	}
	next
}

{
	tab = index($0, "\t")
	id = substr($0, 1, tab - 1)
	path = substr($0, tab + 1)
	if (path ~ /\/$/) {
		if (id in black) bdir[++nb] = path
		next
	}
	n++
	fpath[n] = path
	fblack[n] = (id in black)
	if (tolower(path) ~ /\.epub$/) epub[key(path)] = 1
}

END {
	for (i = 1; i <= n; i++) {
		p = fpath[i]
		if (fblack[i]) continue
		if (tolower(p) ~ /\.pdf$/ && (key(p) in epub)) continue
		skip = 0
		for (j = 1; j <= nb; j++)
			if (substr(p, 1, length(bdir[j])) == bdir[j]) { skip = 1; break }
		if (!skip) print p
	}
}
