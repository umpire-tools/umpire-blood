#!/bin/bash
# Cut a release: bump package.blood's version, commit it, tag it, and push,
# so the manifest version and the git tag cannot drift apart.
#
# Usage:
#   make release                  # patch bump of the latest tag, then push
#   make release patch|minor|major
#   make release VERSION=0.1.0    # named version, then push
#   PUSH=0 make release           # same, but leave the push to you
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

die() { echo "release: $*" >&2; exit 1; }

kind=""
version=""
for arg in "$@"; do
    case "$arg" in
        patch|minor|major)
            [[ -z "$kind" ]] || die "pass one bump kind, not '$kind' and '$arg'"
            kind="$arg"
            ;;
        *)
            [[ "$arg" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "pass a version like 0.0.3 or a bump kind (patch|minor|major), got '$arg'"
            [[ -z "$version" ]] || die "pass one VERSION, not '$version' and '$arg'"
            version="$arg"
            ;;
    esac
done
[[ -z "$kind" || -z "$version" ]] || die "pass VERSION or a bump kind, not both"

latest_tag="$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)"

if [[ -n "$version" ]]; then
    :
elif [[ -n "$latest_tag" ]]; then
    IFS='.' read -r major minor pat <<< "$latest_tag"
    case "$kind" in
        minor) version="$major.$((minor + 1)).0" ;;
        major) version="$((major + 1)).0.0" ;;
        *)     version="$major.$minor.$((pat + 1))" ;;
    esac
else
    version="0.0.1"
fi

newer() { [[ "$1" != "$2" && "$(printf '%s\n' "$1" "$2" | sort -V | tail -1)" == "$2" ]]; }

[[ -z "$(git status --porcelain)" ]] || die "worktree is not clean; commit or stash first"

branch="$(git rev-parse --abbrev-ref HEAD)"
[[ "$branch" == "main" ]] || die "must run on main, not '$branch'"

if git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
    die "tag v$version already exists"
fi

if [[ -n "$latest_tag" ]]; then
    newer "$latest_tag" "$version" || die "$version is not newer than the latest tag v$latest_tag"
fi

file="package.blood"
manifest_version="$(sed -n 's/^[[:space:]]*version: "\([0-9][0-9.]*\)".*/\1/p' "$file")"
if [[ -n "$manifest_version" ]]; then
    newer "$manifest_version" "$version" || die "$version is not newer than the manifest's $manifest_version"
fi

grep -Eq '^[[:space:]]*version: "[0-9]+\.[0-9]+\.[0-9]+"$' "$file" || die "no version line found in $file"
sed -i "s/^\([[:space:]]*version: \"\)[0-9]*\.[0-9]*\.[0-9]*\(\"\)$/\1$version\2/" "$file"
if ! grep -q "version: \"$version\"" "$file"; then
    git checkout -- "$file"
    die "failed to set version in $file"
fi

make check

git add "$file"
git commit -m "🔖 Set package version to $version"
git tag -a "v$version" -m "v$version"

if [[ "${PUSH:-1}" == "0" ]]; then
    echo "tagged v$version; publish with: git push origin main 'v$version'"
else
    git push origin main "v$version"
    echo "published v$version"
fi
