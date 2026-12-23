#!/bin/sh
# Decide what a workflow run has to do. Prints key=value lines for GITHUB_OUTPUT.
#   EVENT    name of the event that started the workflow
#   PUBLISH  true to publish a manual run as well
#   ORIGIN   repository that holds the release tags
set -eu
here=$(cd "$(dirname "$0")" && pwd)
info=$("$here/merge-stable.sh" --check)
current=$(echo "$info" | sed -n 's/^current=//p')
latest=$(echo "$info" | sed -n 's/^latest=//p')

last=$(git ls-remote --tags --refs "$ORIGIN" "v$latest-markw-r*" |
	sed -n 's/.*-markw-r\([0-9]*\)$/\1/p' | sort -n | tail -n1)

# A new kernel version starts at r0, the one of the branch where build.sh says
rel=0
[ "$latest" != "$current" ] ||
	rel=$(sed -n 's/^rel=${PKGREL:-\([0-9]*\)}$/\1/p' "$here/../build.sh")
[ -z "$last" ] || [ "$last" -lt "$rel" ] || rel=$((last + 1))

if [ "$EVENT" = schedule ]; then
	publish=true
	build=false
	[ "$latest" = "$current" ] || [ -n "$last" ] || build=true
else
	publish=${PUBLISH:-false}
	build=true
fi
printf '%s\n' "version=$latest" "rel=$rel" "tag=v$latest-markw-r$rel" \
	"build=$build" "publish=$publish"
