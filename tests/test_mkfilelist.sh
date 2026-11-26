#!/bin/sh
# Check mkfilelist.awk selection rules. Usage: sh tests/test_mkfilelist.sh ["busybox awk"]
set -e
AWK=${1:-awk}
DIR=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

printf 'id1\tA/\nid2\tA/x.epub\nid3\tB/book.pdf\nid4\tB/book.epub\nid5\tB/other.pdf\nid6\tB/bad.epub\nid7\tB/bad.pdf\nid8\tC/n_V2.epub\nid9\tC/n.pdf\nid10\tC/m (1).epub\nid11\tC/m.pdf\nid12\tC/gone.pdf\n' > "$T/listing.tsv"

# Folder link, file link, ?id= link
printf 'Link,Note\nhttps://drive.google.com/drive/folders/id1,folder\n"https://drive.google.com/file/d/id6/view, x",file\nhttps://drive.google.com/open?id=id12,\n' > "$T/bl.csv"
$AWK -f "$DIR/applications/gdrive-sync/mkfilelist.awk" "$T/bl.csv" "$T/listing.tsv" > "$T/out"
printf 'B/book.epub\nB/other.pdf\nC/n_V2.epub\nC/m (1).epub\n' > "$T/want"
diff "$T/want" "$T/out"

# Header-only blacklist must not drop everything
printf 'Link,Note\n' > "$T/bl.csv"
$AWK -f "$DIR/applications/gdrive-sync/mkfilelist.awk" "$T/bl.csv" "$T/listing.tsv" > "$T/out"
[ "$(wc -l < "$T/out")" -eq 7 ]

echo "OK ($AWK)"
