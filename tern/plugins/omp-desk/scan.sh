#!/bin/sh
# Emit one JSON record per session file without reading past the headers.
export LC_ALL=C
root=${1-}
[ -n "$root" ] && [ -d "$root" ] || exit 0
case $root in
	/*) ;;
	*) root=./$root ;;
esac
# Match ASCII control bytes explicitly: UTF-8 continuation bytes are not controls.
unsafe=$(printf '*["\001-\037\177]*')
CDPATH= cd -P "$root" || exit 1
case $PWD in
	$unsafe|*\\*) exit 0 ;;
esac
SCAN_ROOT=${PWD%/}
export SCAN_ROOT

if stat -c '%Y %s %n' . >/dev/null 2>&1; then
	opt=-c fmt='%Y %s %n'
else
	opt=-f fmt='%m %z %N'
fi

# Stay two levels deep and exclude paths that cannot be embedded verbatim in JSON.
find . -path './*/*' -prune -type f -name '*.jsonl' \
	! -path "$unsafe" ! -path '*\\*' \
	-exec stat "$opt" "$fmt" {} + |
awk '{
	file = substr($0, length($1) + length($2) + 3)
	printf "{\"file\":\"%s/%s\",\"mtime\":%s,\"size\":%s,\"head\":[", ENVIRON["SCAN_ROOT"], substr(file, 3), $1, $2
	sep = ""
	for (i = 0; i < 4 && (getline line < file) > 0; i++) {
		if (length(line) <= 100000 && line ~ /^\{.*\}$/) {
			printf "%s%s", sep, line
			sep = ","
		}
		if (index(line, "\"type\":\"session\"")) break
	}
	close(file)
	print "]}"
}'
