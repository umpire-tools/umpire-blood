#!/bin/bash
# Cut a release: bump package.blood's version, commit it, and tag it in one
# step, so the manifest version and the git tag cannot drift apart.
#
# Usage: make release VERSION=0.0.3
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

version="${1:-}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "release: pass a version, e.g. make release VERSION=0.0.3" >&2
    exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
    echo "release: worktree is not clean; commit or stash first" >&2
    exit 1
fi

branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$branch" != "main" ]]; then
    echo "release: must run on main, not '$branch'" >&2
    exit 1
fi

if git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
    echo "release: tag v$version already exists" >&2
    exit 1
fi

latest="$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"
if [[ -n "$latest" ]] && [[ "$(printf '%s\n' "$latest" "$version" | sort -V | tail -1)" != "$version" ]]; then
    echo "release: $version is not newer than the latest tag v$latest" >&2
    exit 1
fi

file="package.blood"
if ! grep -Eq '^[[:space:]]*version: "[0-9]+\.[0-9]+\.[0-9]+"$' "$file"; then
    echo "release: no version line found in $file" >&2
    exit 1
fi
sed -i "s/^\([[:space:]]*version: \"\)[0-9]*\.[0-9]*\.[0-9]*\(\"\)$/\1$version\2/" "$file"

make check

git add "$file"
git commit -m "🔖 Set package version to $version"
git tag -a "v$version" -m "v$version"

echo "tagged v$version; publish with: git push origin main 'v$version'"
