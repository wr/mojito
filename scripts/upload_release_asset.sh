#!/usr/bin/env bash
#
# Attach the DMG to a draft GitHub release, retrying if the upload fails.
#
# Usage:  scripts/upload_release_asset.sh <version> <path-to-dmg>
# Env vars expected:
#   GITHUB_REPO           — e.g. wr/mojito
# Optional:
#   UPLOAD_ATTEMPTS       — defaults to 4
#   UPLOAD_RETRY_SECONDS  — wait before the first retry, doubling each time;
#                           defaults to 15
#
# Succeeds only once GitHub's digest of the asset matches the local file.
# Refuses to touch a published release: a retry deletes the existing asset
# first, which would take down the live download.
#
set -euo pipefail

VERSION="${1:-}"
DMG_PATH="${2:-}"
if [[ -z "$VERSION" || ! -f "$DMG_PATH" ]]; then
    echo "usage: $0 <version> <path-to-dmg>" >&2
    exit 1
fi
if [[ -z "${GITHUB_REPO:-}" ]]; then
    echo "error: GITHUB_REPO is not set" >&2
    exit 1
fi

ATTEMPTS="${UPLOAD_ATTEMPTS:-4}"
DELAY="${UPLOAD_RETRY_SECONDS:-15}"
ASSET_NAME=$(basename "$DMG_PATH")
SHA256=$(shasum -a 256 "$DMG_PATH" | cut -d' ' -f1)

read -r RELEASE_ID IS_DRAFT < <(gh release view "v$VERSION" --repo "$GITHUB_REPO" \
    --json databaseId,isDraft --jq '"\(.databaseId) \(.isDraft)"') || true
if [[ -z "${RELEASE_ID:-}" ]]; then
    echo "error: no release v$VERSION on $GITHUB_REPO." >&2
    exit 1
fi
if [[ "$IS_DRAFT" != "true" ]]; then
    echo "error: v$VERSION is already published; not replacing its download." >&2
    exit 1
fi

# An interrupted upload can leave a partial asset behind, and GitHub rejects a
# second one with the same name.
delete_leftover() {
    local id
    for id in $(gh api "repos/$GITHUB_REPO/releases/$RELEASE_ID/assets" \
        --jq ".[] | select(.name == \"$ASSET_NAME\") | .id"); do
        gh api --method DELETE "repos/$GITHUB_REPO/releases/assets/$id"
    done
}

# `gh api` rather than `gh release upload`, which timed out (HTTP 408) on every
# try for v1.12.0 while this went through.
upload() {
    local digest
    digest=$(gh api --method POST \
        -H "Content-Type: application/x-apple-diskimage" \
        "https://uploads.github.com/repos/$GITHUB_REPO/releases/$RELEASE_ID/assets?name=$ASSET_NAME" \
        --input "$DMG_PATH" --jq .digest) || return 1
    if [[ "$digest" != "sha256:$SHA256" ]]; then
        echo "   GitHub has '$digest', expected 'sha256:$SHA256'" >&2
        return 1
    fi
}

for ((attempt = 1; attempt <= ATTEMPTS; attempt++)); do
    echo "   upload attempt $attempt of $ATTEMPTS"
    if delete_leftover && upload; then
        echo "   uploaded $ASSET_NAME ($SHA256)"
        exit 0
    fi
    if ((attempt < ATTEMPTS)); then
        echo "   failed, trying again in ${DELAY}s" >&2
        sleep "$DELAY"
        DELAY=$((DELAY * 2))
    fi
done

echo "error: couldn't upload $ASSET_NAME after $ATTEMPTS attempts." >&2
exit 1
