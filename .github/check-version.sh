#!/bin/sh
# The version is written in three places: Kezan.toc, which the game and
# every bug report show, the newest entry of CHANGELOG.md, which becomes
# the release's page, and the tag, which names the zip. This fails when
# they differ, so that no zip goes out under another number than the addon
# in it says.
#
#   check-version.sh           the TOC and the changelog agree; prints the version
#   check-version.sh <tag>     the tag is v<version>, or v<version>-beta<number>, too
#
# ci.yml runs it on every pull request, and release.yml on a pushed tag
# before anything else.
set -eu
cd "$(dirname "$0")/.."

fail() {
  echo "check-version: $1" >&2
  exit 1
}

version=$(sed -n 's/^## Version:[[:space:]]*\([^[:space:]]*\)[[:space:]]*$/\1/p' Kezan.toc)
echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' ||
  fail "Kezan.toc's ## Version is \"$version\", not three numbers such as 0.8.0"

entry=$(sed -n 's/^## \([^:[:space:]]*\).*$/\1/p' CHANGELOG.md | head -n 1)
[ "$entry" = "$version" ] ||
  fail "Kezan.toc says $version, and the newest entry of CHANGELOG.md is for \"$entry\""

# Players read this file as it is, in the zip and on the store pages.
if grep -q '<!--' CHANGELOG.md; then
  fail "CHANGELOG.md still holds a comment, a place left to fill in"
fi

if [ $# -gt 0 ]; then
  # A beta of 0.8.0 is 0.8.0 to the addon: only its tag says beta.
  tagged=$(echo "$1" | sed -n 's/^v\([0-9.]*\)\(-beta[0-9][0-9]*\)\{0,1\}$/\1/p')
  [ "$tagged" = "$version" ] ||
    fail "the tag is \"$1\", and Kezan.toc says $version: tag v$version, or v$version-beta1 for a beta"
fi

echo "$version"
