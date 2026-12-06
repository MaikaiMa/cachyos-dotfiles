#!/bin/sh
# Exercise anytype-cd and anytype-mcp against a fake Anytype API.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_anytype-cd
mcp=$repo_root/chezmoi/dot_local/bin/executable_anytype-mcp
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
mkdir -p "$fake_bin"
config=$test_dir/config/anytype-cd/config

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' \
	'[ -n "${KEY-}" ] && printf "%s" "$KEY"' >"$fake_bin/secret-tool"
printf '%s\n' '#!/bin/sh' ':' >"$fake_bin/sleep"

# shellcheck disable=SC2016
cat >"$fake_bin/curl" <<'EOF'
#!/bin/sh
cat >>"$CALLS.stdin"
method=GET data= form= out=/dev/null url=
while [ $# -gt 0 ]; do
	case $1 in
	-o) out=$2 && shift ;;
	-X) method=$2 && shift ;;
	--data-binary) data=$2 && shift ;;
	-F) form=$2 && shift ;;
	-w | -H | --config) shift ;;
	-s) ;;
	*) url=$1 ;;
	esac
	shift
done
printf '%s %s\n' "$method" "${url#http://127.0.0.1:31009}" >>"$CALLS"
printf '%s\n' "$*" >>"$CALLS.argv"
if [ -n "${STATUS-}" ]; then
	printf '%s' "$STATUS"
	[ "$STATUS" != 000 ] || exit 7
	exit 0
fi
if [ -n "${LIMIT_ONCE-}" ] && [ ! -e "$LIMIT_ONCE" ]; then
	: >"$LIMIT_ONCE"
	printf '%s' 429
	exit 0
fi
path=${url#http://127.0.0.1:31009}
status=200
case "$method $path" in
"GET /v1/spaces?offset=0&limit=100")
	body='{"data":[{"id":"sp1","name":"Home"},{"id":"sp2","name":"Work"}],"pagination":{"has_more":false}}' ;;
"GET /v1/spaces/sp1/types?offset=0&limit=100")
	body='{"data":[{"id":"t1","key":"cd","name":"CD","properties":[
		{"id":"p1","key":"artist","format":"text","name":"Artist"},
		{"id":"p2","key":"year","format":"number","name":"Year"},
		{"id":"p3","key":"genre","format":"multi_select","name":"Genre"},
		{"id":"p4","key":"medium","format":"select","name":"Medium"},
		{"id":"p5","key":"cover","format":"files","name":"Cover"},
		{"id":"p6","key":"owner","format":"objects","name":"Owner"}]},
		{"id":"t2","key":"page","name":"Page","properties":[]},
		{"key":"old","name":"Old","archived":true}],"pagination":{"has_more":false}}' ;;
"POST /v1/spaces/sp1/search?offset=0&limit=100")
	case $data in
	*'"query":"existing album"'* | *'"query":"Existing Album"'*)
		body='{"data":[{"id":"obj1","name":"Existing Album","properties":[]}],"pagination":{"has_more":false}}' ;;
	*'"query"'*) body='{"data":[],"pagination":{"has_more":false}}' ;;
	*) body='{"data":[{"id":"obj1","name":"Existing Album","properties":[
		{"key":"artist","format":"text","text":"Band"},
		{"key":"genre","format":"multi_select","multi_select":[{"key":"rock","name":"Rock"}]},
		{"key":"medium","format":"select","select":{"key":"cd_tag","name":"CD"}},
		{"key":"created_date","format":"date","date":"2026-01-01"}]}],"pagination":{"has_more":true}}' ;;
	esac ;;
"POST /v1/spaces/sp1/search?offset=100&limit=100")
	body='{"data":[{"id":"obj2","name":"Second","properties":[{"key":"year","format":"number","number":1999}]}],"pagination":{"has_more":false}}' ;;
"GET /v1/spaces/sp1/properties/p3/tags?offset=0&limit=100")
	body='{"data":[{"key":"rock","name":"Rock"},{"key":"pop","name":"Pop"}],"pagination":{"has_more":false}}' ;;
"GET /v1/spaces/sp1/properties/p4/tags?offset=0&limit=100")
	body='{"data":[{"key":"cd_tag","name":"CD"}],"pagination":{"has_more":false}}' ;;
"POST /v1/spaces/sp1/properties/p3/tags")
	printf '%s\n' "$data" >"$CALLS.tag"
	body='{"tag":{"key":"new_tag","name":"Jazz"}}' ;;
"POST /v1/spaces/sp1/objects")
	printf '%s\n' "$data" >"$CALLS.object"
	status=201
	body='{"object":{"id":"obj9"}}' ;;
"GET /v1/spaces/sp1/members?offset=0&limit=100")
	body='{"data":[{"id":"_participant_sp1_me","name":"Maikel"},{"id":"_participant_sp1_lotte","name":"Lotte"}],"pagination":{"has_more":false}}' ;;
"GET /v1/spaces/sp1/types/t1/templates?offset=0&limit=100")
	if [ -n "${TEMPLATES-}" ]; then
		body='{"data":[{"id":"tpl1","name":""},{"id":"tpl2","name":"Vinyl"}],"pagination":{"has_more":false}}'
	else
		body='{"data":[{"id":"tpl1","name":""}],"pagination":{"has_more":false}}'
	fi ;;
"POST /v2/spaces/sp1/files")
	printf '%s\n' "$form" >>"$CALLS.upload"
	case $form in
	*.jpg*) body='{"id":"file1","mime_type":"image/jpeg"}' ;;
	*) body='{"id":"file2","mime_type":"application/pdf"}' ;;
	esac ;;
"PATCH /v2/spaces/sp1/objects/obj9")
	printf '%s\n' "$data" >"$CALLS.patch"
	body='{"diff_stats":{"blocks_added":1}}' ;;
*)
	status=404
	body='{"message":"not found"}' ;;
esac
printf '%s\n' "$body" >"$out"
printf '%s' "$status"
EOF
chmod +x "$fake_bin/curl" "$fake_bin/secret-tool" "$fake_bin/sleep"

calls=$test_dir/calls
run() {
	rm -f "$calls" "$calls.stdin" "$calls.argv" "$calls.object" "$calls.tag" "$calls.upload" "$calls.patch"
	KEY=${KEY-secret-key} ANYTYPE_CD_CONFIG=$config PATH=$fake_bin:$PATH CALLS=$calls \
		sh "$helper" "$@"
}

run --help >/dev/null || fail '--help must work.'
run frobnicate >/dev/null 2>&1 && fail 'An unknown command must fail.'
KEY='' run spaces >/dev/null 2>"$test_dir/err" && fail 'A missing key must fail.'
grep -q set-anytype-key "$test_dir/err" || fail 'A missing key must point at set-anytype-key.sh.'

[ "$(run spaces)" = "$(printf 'sp1\tHome\nsp2\tWork')" ] || fail 'spaces must print id and name.'
grep -q secret-key "$calls.argv" && fail 'The key must never be a curl argument.'
grep -q 'Authorization: Bearer secret-key' "$calls.stdin" || fail 'The key must reach curl on stdin.'

run list >/dev/null 2>&1 && fail 'list without a chosen type must fail.'
run types Home | grep -qx "$(printf 'cd\tCD')" || fail 'types must list the types of a named space.'
run types Home | grep -q old && fail 'types must hide archived types.'
run use Home Nope >/dev/null 2>&1 && fail 'use with an unknown type must fail.'
[ "$(run use Home CD)" = 'Using CD in Home.' ] || fail 'use must accept a type name.'
printf 'space=sp1\ntype=cd\n' | cmp -s - "$config" || fail 'use must store the space id and type key.'

[ "$(run schema | wc -l)" -eq 6 ] || fail 'schema must list every property.'
run schema | grep -qx "$(printf 'genre\tmulti_select\tGenre')" || fail 'schema must print key, format and name.'

run list >"$test_dir/list"
[ "$(wc -l <"$test_dir/list")" -eq 2 ] || fail 'list must follow pagination.'
head -n 1 "$test_dir/list" | jq -e '.artist == "Band" and .genre == ["Rock"] and .medium == "CD" and (has("created_date") | not)' >/dev/null ||
	fail 'list must flatten the type properties and drop others.'
tail -n 1 "$test_dir/list" | jq -e '.year == 1999' >/dev/null || fail 'list must keep numbers.'

run add 'New Album' artist=Band year=1999 'genre=Rock, pop' medium=cd >/dev/null ||
	fail 'add with valid values must succeed.'
jq -e '.type_key == "cd" and .name == "New Album" and .template_id == "tpl1" and .properties == [
	{key: "artist", text: "Band"}, {key: "year", number: 1999},
	{key: "genre", multi_select: ["rock", "pop"]}, {key: "medium", select: "cd_tag"}]' "$calls.object" >/dev/null ||
	fail 'add must build values by property format and resolve tags by name.'

run add 'Bad' year=abc >/dev/null 2>&1 && fail 'A non-number must fail.'
[ ! -e "$calls.object" ] || fail 'A rejected value must not create an object.'
run add 'Bad' nope=1 >/dev/null 2>&1 && fail 'An unknown property must fail.'
run add 'Bad' cover="$test_dir/missing.jpg" >/dev/null 2>&1 && fail 'A missing file must fail.'
[ ! -e "$calls.upload" ] || fail 'A missing file must not upload anything.'
run add 'Bad' 'genre=Nope' cover="$fake_bin/sleep" >/dev/null 2>&1 && fail 'A missing tag must fail.'
[ ! -e "$calls.upload" ] || fail 'A refused value must not leave an uploaded file behind.'

cover_dir="$test_dir/A \"quoted\" dir"
mkdir -p "$cover_dir"
: >"$cover_dir/Muziek - Band - Album.jpg"
run add 'Covered' "cover=$cover_dir/Muziek - Band - Album.jpg" >/dev/null || fail 'add with a cover must succeed.'
grep -qxF "file=@\"$test_dir/A \\\"quoted\\\" dir/Muziek - Band - Album.jpg\"" "$calls.upload" ||
	fail 'A file must be uploaded as a quoted multipart path.'
jq -e '.properties == [{key: "cover", files: ["file1"]}] and .template_id == "tpl1"' "$calls.object" >/dev/null ||
	fail 'An uploaded file must be set on its property.'
jq -e '.ops == [{op: "insert_blocks", blocks: [{type: "image", object_id: "file1", style: "embed"}]}]' "$calls.patch" >/dev/null ||
	fail 'An uploaded image must be appended to the page through /v2.'
: >"$test_dir/manual.pdf"
run add 'Manual' "cover=$test_dir/manual.pdf" >/dev/null || fail 'add with a non-image file must succeed.'
[ ! -e "$calls.patch" ] || fail 'A non-image file must not be embedded.'

run add 'Owned' 'owner=maikel, bafyother' >/dev/null || fail 'add with object links must succeed.'
jq -e '.properties == [{key: "owner", objects: ["_participant_sp1_me", "bafyother"]}]' "$calls.object" >/dev/null ||
	fail 'Object links must take member names and object ids.'
run add 'Owned' owner=Nobody >/dev/null 2>"$test_dir/err" && fail 'An unknown member must fail.'
grep -q 'members: Maikel, Lotte' "$test_dir/err" || fail 'An unknown member must list the members.'

TEMPLATES=two run add 'Two' >/dev/null 2>"$test_dir/err" && fail 'Several templates without a choice must fail.'
grep -q 'tpl2 Vinyl' "$test_dir/err" || fail 'Several templates must be listed.'
[ ! -e "$calls.object" ] || fail 'Several templates without a choice must not create an object.'
printf 'template=tpl2\n' >>"$config"
TEMPLATES=two run add 'Two' >/dev/null || fail 'A configured template must be used.'
jq -e '.template_id == "tpl2"' "$calls.object" >/dev/null || fail 'The configured template must be sent.'
printf 'space=sp1\ntype=cd\n' >"$config"
run add 'Bad' artist >/dev/null 2>&1 && fail 'A value without = must fail.'

run add 'Existing Album' >/dev/null 2>&1 && fail 'A duplicate name must fail.'
[ ! -e "$calls.object" ] || fail 'A duplicate must not create an object.'
run add --force 'Existing Album' >/dev/null || fail '--force must add a duplicate.'

run add 'Jazz Album' genre=Jazz >/dev/null 2>"$test_dir/err" && fail 'A missing tag must fail.'
grep -q 'existing: Rock, Pop' "$test_dir/err" || fail 'A missing tag must list the existing tags.'
run add --new-tags 'Jazz Album' genre=Jazz >/dev/null || fail '--new-tags must create a missing tag.'
jq -e '.name == "Jazz" and .color == "grey"' "$calls.tag" >/dev/null || fail '--new-tags must create the tag by name.'
jq -e '.properties == [{key: "genre", multi_select: ["new_tag"]}]' "$calls.object" >/dev/null ||
	fail '--new-tags must use the created tag.'

limit_marker=$test_dir/limited
LIMIT_ONCE=$limit_marker run spaces >/dev/null || fail 'A rate limit must be retried.'
[ "$(grep -c '^GET /v1/spaces' "$calls")" -eq 2 ] || fail 'A rate limit must retry the same request.'

STATUS=401 run spaces >/dev/null 2>"$test_dir/err" && fail 'A rejected key must fail.'
grep -q set-anytype-key "$test_dir/err" || fail 'A rejected key must point at set-anytype-key.sh.'
STATUS=000 run spaces >/dev/null 2>"$test_dir/err" && fail 'A closed app must fail.'
grep -q 'start Anytype' "$test_dir/err" || fail 'A closed app must say to start Anytype.'

# anytype-mcp: the key goes into the headers variable, the package is pinned.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*" "$OPENAPI_MCP_HEADERS" "${ANYTYPE_API_BASE_URL-unset}"' >"$fake_bin/npx"
chmod +x "$fake_bin/npx"
KEY=secret-key PATH=$fake_bin:$PATH sh "$mcp" >"$test_dir/mcp"
sed -n 1p "$test_dir/mcp" | grep -Eqx -- '-y @anyproto/anytype-mcp@[0-9]+\.[0-9]+\.[0-9]+' ||
	fail 'anytype-mcp must run a pinned package version.'
sed -n 2p "$test_dir/mcp" | jq -e '.Authorization == "Bearer secret-key" and .["Anytype-Version"] == "2025-11-08"' >/dev/null ||
	fail 'anytype-mcp must pass the key and API version as headers.'
[ "$(sed -n 3p "$test_dir/mcp")" = unset ] || fail 'anytype-mcp must keep the default API address.'
KEY='' PATH=$fake_bin:$PATH sh "$mcp" >/dev/null 2>&1 && fail 'anytype-mcp without a key must fail.'

printf '%s\n' 'anytype-cd tests passed.'
