#!/usr/bin/env bash
# Builds a complete copy of the addon for a local install: the committed files the
# packager would ship, plus the libraries that .pkgmeta fetches (LibKeystone).
# Fails if a file that the TOC loads is missing from the result.
#   tools/build-install.sh <output folder> [git ref, default HEAD]
# Copy the contents of the output folder into Interface\AddOns\FuriedLFG.
set -euo pipefail

[ $# -ge 1 ] || { echo "usage: $0 <output folder> [git ref]" >&2; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
ref=${2:-HEAD}
cd "$(dirname "$0")/.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/addon"
git archive "$ref" | tar -x -C "$work/addon"
tr -d '\r' < "$work/addon/.pkgmeta" > "$work/pkgmeta"

# Prints the indented lines below a top-level key of .pkgmeta
section() { awk -v key="$1:" '/^[^ #]/ { on = ($1 == key); next } on && NF && $1 !~ /^#/' "$work/pkgmeta"; }

# "  Libs/Name: https://host/repo.git/folder/in/repo"
while read -r path url; do
	path=${path%:}
	repo=${url%%.git*}.git
	folder=${url#"$repo"}
	echo "Fetching $path from $repo"
	git clone -q --depth 1 "$repo" "$work/external" < /dev/null
	rm -rf "$work/external/.git"
	mkdir -p "$work/addon/$path"
	cp -r "$work/external$folder/." "$work/addon/$path/"
	rm -rf "$work/external"
done < <(section externals)

while read -r _ path; do
	rm -rf "${work:?}/addon/$path"
done < <(section ignore)
rm -rf "$work/addon/.github" # the packager leaves out dot folders by itself

missing=0
while read -r file; do
	if [ ! -f "$work/addon/$file" ]; then
		echo "Missing: $file is in the TOC but not in the build" >&2
		missing=1
	fi
done < <(tr -d '\r' < "$work/addon/FuriedLFG.toc" | grep -v '^#' | grep -v '^[[:space:]]*$' | tr '\\' '/')
[ "$missing" = 0 ] || exit 1

cp -r "$work/addon/." "$out/"
echo "Built $(sed -n 's/^## Version: *//p' "$out/FuriedLFG.toc" | tr -d '\r') in $out"
