#!/bin/sh
# Merge the latest stable release of the current series (7.4.y) into HEAD.
# Works in a shallow clone: only the trees of the releases are fetched, and the
# result is one commit on top of HEAD that names the release it brings in.
#
#   merge-stable.sh --check   print the current and the latest version
#   merge-stable.sh           merge, leaves HEAD alone if there is nothing new
set -eu

STABLE=${STABLE:-https://github.com/gregkh/linux}

val() { sed -n "s/^$1 = *//p" Makefile | head -n1; }
series=$(val VERSION).$(val PATCHLEVEL)
sub=$(val SUBLEVEL)
[ -z "$(val EXTRAVERSION)" ] || { echo "not a release: $(val EXTRAVERSION)" >&2; exit 1; }

tag() { [ "$1" = 0 ] && echo "v$series" || echo "v$series.$1"; }

tags=$(git ls-remote --tags --refs "$STABLE" "v$series" "v$series.*")
new=$(echo "$tags" | sed -n "s#.*refs/tags/v$series\.\([0-9]*\)\$#\1#p" | sort -n | tail -n1)
new=${new:-0}
# Never go back, should the list of tags be incomplete
[ "$new" -ge "$sub" ] || { echo "latest is $series.$new, older than $series.$sub" >&2; exit 1; }

echo "current=$series.$sub"
echo "latest=$series.$new"
[ "${1:-}" = --check ] && exit 0
[ "$new" = "$sub" ] && exit 0

git fetch -q --depth=1 --no-tags "$STABLE" \
	"+refs/tags/$(tag "$sub"):refs/stable/base" "+refs/tags/$(tag "$new"):refs/stable/new"
base=$(git rev-parse 'refs/stable/base^{commit}')
rel=$(git rev-parse 'refs/stable/new^{commit}')

if ! out=$(git merge-tree --write-tree --name-only --merge-base="$base" HEAD "$rel"); then
	echo "Conflicts between $(tag "$new") and the msm8953 patches:" >&2
	echo "$out" | sed 1d >&2
	exit 3
fi

commit=$(printf 'Merge Linux %s.%s\n\nSquashed changes from %s to %s of the stable tree,\ncommit %s.\n' \
	"$series" "$new" "$(tag "$sub")" "$(tag "$new")" "$rel" |
	git commit-tree -p HEAD "$(echo "$out" | head -n1)")
git reset -q --hard "$commit"
