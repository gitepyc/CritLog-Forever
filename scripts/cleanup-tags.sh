#!/usr/bin/env bash
# Deletes -dev.N git tags that are no longer needed, in two cases:
#
# 1. Their target version already has (or is older than) a real release (a
#    plain X.Y.Z or X.Y.Z.W tag, no -dev suffix) - CHANGELOG.md folds their
#    content into that release's own entry, so the tag itself is clutter.
# 2. They're a superseded dev build of a version that hasn't been released
#    yet - only the highest -dev.N per unreleased version is kept.
#
# Real release tags are never touched. Without any real release yet, only
# case 2 applies.
#
# Dry run by default - prints what would be deleted. Pass --yes to delete
# the tags on `origin` and locally. Releases attached to deleted tags are
# not removed; delete them on the forge afterwards.
set -euo pipefail

cd "$(dirname "$0")/.."

DRY_RUN=true
if [[ "${1:-}" == "--yes" ]]; then
    DRY_RUN=false
fi

tags=$(git ls-remote --tags --refs origin | sed 's#.*refs/tags/##')

latest_release=$(echo "$tags" | grep -E '^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$' | sort -V | tail -1 || true)
echo "Latest real release: ${latest_release:-none}"

to_delete=()
declare -A highest_dev_num
declare -A highest_dev_tag
unreleased_dev_tags=()
unreleased_dev_versions=()

while IFS= read -r tag; do
    [[ "$tag" =~ ^([0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?)-dev\.([0-9]+)$ ]] || continue
    version="${BASH_REMATCH[1]}"
    devNum="${BASH_REMATCH[3]}"

    if [[ -n "$latest_release" ]]; then
        newer=$(printf '%s\n%s\n' "$version" "$latest_release" | sort -V | tail -1)
        if [[ "$newer" == "$latest_release" ]]; then
            # Case 1: already folded into a real release.
            to_delete+=("$tag")
            continue
        fi
    fi

    # Case 2: not yet released - keep only the highest -dev.N per version.
    unreleased_dev_tags+=("$tag")
    unreleased_dev_versions+=("$version")
    if [[ -z "${highest_dev_num[$version]:-}" || "$devNum" -gt "${highest_dev_num[$version]}" ]]; then
        highest_dev_num[$version]="$devNum"
        highest_dev_tag[$version]="$tag"
    fi
done <<< "$tags"

for i in "${!unreleased_dev_tags[@]}"; do
    tag="${unreleased_dev_tags[$i]}"
    version="${unreleased_dev_versions[$i]}"
    if [[ "$tag" != "${highest_dev_tag[$version]}" ]]; then
        to_delete+=("$tag")
    fi
done

if [[ ${#to_delete[@]} -eq 0 ]]; then
    echo "Nothing to clean up."
    exit 0
fi

echo "Tags to delete (${#to_delete[@]}):"
printf '  %s\n' "${to_delete[@]}"

if $DRY_RUN; then
    echo
    echo "Dry run - nothing deleted. Re-run with --yes to actually delete."
    exit 0
fi

for tag in "${to_delete[@]}"; do
    echo "Deleting tag $tag..."
    git push origin --delete "$tag"
    git tag -d "$tag" >/dev/null 2>&1 || true
done

echo "Done - ${#to_delete[@]} tags removed. Delete their releases on the forge if any exist."
