#!/bin/sh
# Bring the album genres of a FLAC library in line with docs/music-genres.md.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
table=$repo_root/docs/music-genres.md
whitelist=$repo_root/chezmoi/dot_config/beets/genres/whitelist.txt
mode=dry-run
library=
only_album=

usage() {
	cat <<'EOF'
Usage: scripts/music-genres.sh [--dry-run | --apply] [--table FILE]
                               [--album 'Artist/Album (Year)'] LIBRARY

Sets the GENRE tags of every FLAC in LIBRARY/Artist/Album (Year)/ to the
proposed genres in the album table of docs/music-genres.md, one GENRE field
per genre. --dry-run (the default) only prints what would change; --album
limits the run to one row of the table.
EOF
}

die() {
	printf 'music-genres: %s\n' "$*" >&2
	exit 1
}

while [ "$#" -gt 0 ]; do
	case $1 in
	--dry-run) mode=dry-run ;;
	--apply) mode=apply ;;
	--table)
		[ "$#" -ge 2 ] || die '--table needs a file'
		table=$2
		shift
		;;
	--album)
		[ "$#" -ge 2 ] || die '--album needs an Artist/Album (Year) path'
		only_album=$2
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	-*) die "unknown option: $1" ;;
	*)
		[ -z "$library" ] || die 'give exactly one library directory'
		library=$1
		;;
	esac
	shift
done

[ -n "$library" ] || {
	usage >&2
	exit 2
}
[ -d "$library" ] || die "library is not a directory: $library"
[ -f "$table" ] || die "album table not found: $table"
[ -f "$whitelist" ] || die "whitelist not found: $whitelist"
command -v metaflac >/dev/null 2>&1 || die 'metaflac is missing; install the flac package'

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

# Families are the names under "# Families" in the whitelist; every other
# name is a subgenre.
awk '
	/^# / { section = substr($0, 3); next }
	/^#/ || /^[[:space:]]*$/ { next }
	{ print (section == "Families" ? "family" : "sub") "\t" $0 }
' "$whitelist" >"$work/vocabulary"

awk -F'|' '
	/<!-- album-genres:start -->/ { inside = 1; next }
	/<!-- album-genres:end -->/ { inside = 0 }
	!inside || !/^\|/ { next }
	{
		album = $2; proposed = $4
		gsub(/`/, "", album)
		gsub(/^[[:space:]]+|[[:space:]]+$/, "", album)
		gsub(/^[[:space:]]+|[[:space:]]+$/, "", proposed)
		if (album == "Album" || album ~ /^:?-+:?$/) next
		print album "\t" proposed
	}
' "$table" >"$work/albums"

[ -s "$work/albums" ] || die "no album rows between the album-genres markers in $table"

if [ -n "$only_album" ]; then
	awk -F'\t' -v album="$only_album" '$1 == album' "$work/albums" >"$work/selected"
	[ -s "$work/selected" ] || die "no row for $only_album in $table"
	mv -- "$work/selected" "$work/albums"
fi

# Splits "A; B; C" into one genre per line.
split_genres() {
	printf '%s\n' "$1" | tr ';' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' || true
}

check_proposal() {
	album=$1
	genres=$2
	count=$(printf '%s\n' "$genres" | grep -c . || true)
	[ "$count" -ge 1 ] || die "$album: no proposed genre"
	[ "$count" -le 3 ] || die "$album: $count genres, the limit is 3"
	position=0
	while IFS= read -r genre; do
		position=$((position + 1))
		kind=$(awk -F'\t' -v name="$genre" '$2 == name { print $1; exit }' "$work/vocabulary")
		[ -n "$kind" ] || die "$album: '$genre' is not in the vocabulary"
		if [ "$position" -eq 1 ] && [ "$kind" != family ]; then
			die "$album: the first genre must be a family, not '$genre'"
		fi
		if [ "$position" -gt 1 ] && [ "$kind" != sub ]; then
			die "$album: '$genre' is a family; only the first genre may be one"
		fi
	done <<EOF
$genres
EOF
}

write_genres() {
	file=$1
	genres=$2
	set -- --remove-tag=GENRE
	while IFS= read -r genre; do
		set -- "$@" "--set-tag=GENRE=$genre"
	done <<EOF
$genres
EOF
	metaflac "$@" -- "$file"
}

changed_files=0
unchanged_files=0
missing_albums=0

while IFS="$(printf '\t')" read -r album proposed; do
	genres=$(split_genres "$proposed")
	check_proposal "$album" "$genres"
	printf '%s\n' "$album" >>"$work/listed"

	dir=$library/$album
	if [ ! -d "$dir" ]; then
		printf 'missing   %s\n' "$album"
		missing_albums=$((missing_albums + 1))
		continue
	fi

	target=$(printf '%s\n' "$genres" | paste -sd'|' -)
	: >"$work/album-changes"
	for file in "$dir"/*.flac; do
		[ -f "$file" ] || continue
		current=$(metaflac --show-tag=GENRE -- "$file" | sed 's/^[^=]*=//' | paste -sd'|' -)
		if [ "$current" = "$target" ]; then
			unchanged_files=$((unchanged_files + 1))
			continue
		fi
		printf '%s\n' "$current" >>"$work/album-changes"
		changed_files=$((changed_files + 1))
		if [ "$mode" = apply ]; then
			write_genres "$file" "$genres"
		fi
	done

	if [ -s "$work/album-changes" ]; then
		sort "$work/album-changes" | uniq -c | while read -r tracks current; do
			printf 'change    %s (%s tracks)\n          [%s] -> [%s]\n' \
				"$album" "$tracks" "$current" "$target"
		done
	fi
done <"$work/albums"

for dir in "$library"/*/*/; do
	[ -z "$only_album" ] || break
	[ -d "$dir" ] || continue
	album=${dir#"$library"/}
	album=${album%/}
	if ! grep -Fxq -- "$album" "$work/listed"; then
		printf 'no row    %s\n' "$album"
	fi
done

if [ "$mode" = apply ]; then
	verb=changed
else
	verb='would change'
fi
printf '\n%s %s files, %s already right, %s listed albums missing (%s).\n' \
	"$verb" "$changed_files" "$unchanged_files" "$missing_albums" "$mode"
