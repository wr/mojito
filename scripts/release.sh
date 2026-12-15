#!/usr/bin/env bash
#
# Release script for Mojito.
#
# Usage:  scripts/release.sh <version>
# Env vars expected (set up once, then forget):
#   APPLE_ID                — your Apple ID email
#   APPLE_TEAM_ID           — your 10-char team ID
#   APPLE_APP_SPECIFIC_PWD  — app-specific password from appleid.apple.com
#   GITHUB_REPO             — e.g. wr/mojito
#   KLIPY_API_KEY           — GIF search key baked into the build
#
# Optional:
#   SPARKLE_PRIVATE_KEY_PATH — path to an exported EdDSA private key file. If
#                              unset (recommended), sign_update reads the key
#                              from your login keychain — that's where
#                              ./bin/generate_keys stored it.
#   HOMEBREW_TAP_REPO        — defaults to <owner of GITHUB_REPO>/homebrew-tap.
#
# What it does:
#   1. Builds Release with Xcode, signed with Developer ID.
#   2. Wraps Mojito.app in a DMG with create-dmg.
#   3. Submits the DMG to Apple notarytool, waits, staples.
#   4. Signs the DMG with Sparkle's EdDSA key, captures the signature.
#   5. Creates a draft GitHub Release and uploads the DMG to it
#      (scripts/upload_release_asset.sh). Drafts aren't public.
#   6. Commits the version bump to main and pushes it.
#   7. Publishes the release, tagged at that commit — so the tag describes the
#      source the DMG was built from.
#   8. Updates appcast.xml on the gh-pages branch with the new entry.
#   9. Bumps the Homebrew cask in the tap (scripts/update_homebrew_cask.sh).
#
# Must be run from a clean `main` that's in sync with origin; it refuses
# otherwise, since step 6 would otherwise commit unrelated work.
#
# Things you must do before this works:
#   - Apple Developer Program membership ($99/yr).
#   - Developer ID Application certificate installed in your login keychain.
#   - Run once:  xcrun notarytool store-credentials AC_PASSWORD --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PWD"
#   - Generate a Sparkle keypair (only once):  ./bin/generate_keys
#     The PUBLIC key it prints goes into project.yml under SUPublicEDKey
#     (then `xcodegen generate`). The PRIVATE key stays in your keychain.
#     To export it for backup:  ./bin/generate_keys -x mojito-sparkle.key
#     (store that file somewhere safe — losing it means users on old versions
#     can never be auto-updated again.)
#   - brew install create-dmg gh
#
set -euo pipefail

VERSION="${1:-}"
if [[ -z "$VERSION" ]]; then
    echo "usage: $0 <version>  (e.g. 0.2.0)" >&2
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

# Load project-local env (gitignored). Holds APPLE_TEAM_ID, GITHUB_REPO,
# and any other developer-specific values that shouldn't be in version control.
if [[ -f "$REPO_ROOT/.env" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "$REPO_ROOT/.env"
    set +a
fi

require() {
    local var="$1"
    if [[ -z "${!var:-}" ]]; then
        echo "error: $var is not set" >&2
        exit 1
    fi
}
require APPLE_TEAM_ID
require GITHUB_REPO

# Refuse to release if the Sparkle EdDSA public key isn't embedded. Shipping
# with an empty SUPublicEDKey means Sparkle would have no signature anchor to
# verify against — even though SUFeedURL is HTTPS, that's not a substitute for
# update signing (DNS, CDN, or a compromised gh-pages branch could all serve
# malicious payloads).
INFO_PLIST="$REPO_ROOT/Resources/Info.plist"
SU_PUBKEY=$(plutil -extract SUPublicEDKey raw "$INFO_PLIST" 2>/dev/null || true)
if [[ -z "$SU_PUBKEY" || "$SU_PUBKEY" == "<null>" ]]; then
    echo "error: SUPublicEDKey in Resources/Info.plist is empty." >&2
    echo "       Generate a keypair once with Sparkle's generate_keys tool:" >&2
    echo "         ./bin/generate_keys" >&2
    echo "       Put the PUBLIC key into project.yml under SUPublicEDKey," >&2
    echo "       run 'xcodegen generate', and store the PRIVATE key at" >&2
    echo "       \$SPARKLE_PRIVATE_KEY_PATH (chmod 600). Never commit it." >&2
    exit 1
fi

# Refuse to release without a KLIPY API key — a keyless build ships GIF search
# showing "API key required" for everyone. The build's pre-build phase
# regenerates EmbeddedKlipyKey.swift from env/.env, so an existing keyed copy
# on disk proves nothing: run the same generator now and inspect what it wrote.
python3 "$REPO_ROOT/scripts/build_klipy_key.py"
KLIPY_KEY_FILE="$REPO_ROOT/Sources/Mojito/GifPicker/EmbeddedKlipyKey.swift"
if ! grep -q 'decode(\[0x' "$KLIPY_KEY_FILE"; then
    echo "error: no KLIPY API key, so this build would ship with GIF search broken." >&2
    echo "       Set KLIPY_API_KEY in your environment or in .env:" >&2
    echo "         KLIPY_API_KEY=<your key>" >&2
    if [[ -n "${GIPHY_API_KEY:-}" ]]; then
        echo "       (GIPHY_API_KEY is set but unused — GIF search is KLIPY-only now.)" >&2
    fi
    exit 1
fi

# Refuse to release without a changelog entry for this version. The
# `## v$VERSION` section in CHANGELOG.md is the single source of truth for the
# GitHub release body and the Sparkle notes (re-extracted below). This is
# checked here — before the ~4-minute build + notarize — so a missing entry
# fails in seconds instead of after all the expensive, irreversible work.
CHANGELOG_CHECK=$(awk -v header="## v$VERSION" '
    $0 == header { capture = 1; next }
    capture && /^## v[0-9]/ { exit }
    capture { print }
' "$REPO_ROOT/CHANGELOG.md")
if [[ -z "$CHANGELOG_CHECK" ]]; then
    echo "error: no '## v$VERSION' section found in CHANGELOG.md." >&2
    echo "       Add a '## v$VERSION' entry before releasing." >&2
    exit 1
fi

# The version bump is committed and tagged further down, so the tree has to be
# clean going in — otherwise that commit sweeps up whatever else is lying
# around, and the tag stops describing the released source.
RELEASE_BRANCH="main"
CURRENT_BRANCH=$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD)
if [[ "$CURRENT_BRANCH" != "$RELEASE_BRANCH" ]]; then
    echo "error: on branch '$CURRENT_BRANCH', expected '$RELEASE_BRANCH'." >&2
    exit 1
fi
if [[ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]]; then
    echo "error: working tree is dirty. Commit or stash first:" >&2
    git -C "$REPO_ROOT" status --short >&2
    exit 1
fi
# The bump is pushed to `origin` but the release is cut against $GITHUB_REPO.
# If those are different repos every other guard still passes, and then
# `--target` fails because origin's new SHA doesn't exist in $GITHUB_REPO.
ORIGIN_URL=$(git -C "$REPO_ROOT" remote get-url origin)
if [[ "$ORIGIN_URL" != *"$GITHUB_REPO"* ]]; then
    echo "error: origin ($ORIGIN_URL) is not GITHUB_REPO ($GITHUB_REPO)." >&2
    exit 1
fi

# Stop a re-run of an already-released version *before* it pushes anything.
# The bump is unconditional, so without this a retry burns a build number and
# lands a public "Release vX.Y.Z" commit for a release that can't be published.
if git -C "$REPO_ROOT" ls-remote --exit-code --tags origin "refs/tags/v$VERSION" >/dev/null 2>&1; then
    echo "error: tag v$VERSION already exists on origin." >&2
    echo "       Releasing the same version twice isn't supported — bump it." >&2
    exit 1
fi
# Separate check: a run that stopped partway can leave a draft behind without
# ever creating the tag, which the check above wouldn't catch.
if gh release view "v$VERSION" --repo "$GITHUB_REPO" >/dev/null 2>&1; then
    echo "error: release v$VERSION already exists on $GITHUB_REPO." >&2
    echo "       Delete it (gh release delete v$VERSION) or bump the version." >&2
    exit 1
fi

# Checked now so the push at the end can't fail after the release is public.
git -C "$REPO_ROOT" fetch --quiet origin "$RELEASE_BRANCH"
AHEAD=$(git -C "$REPO_ROOT" rev-list --count "origin/$RELEASE_BRANCH..HEAD")
BEHIND=$(git -C "$REPO_ROOT" rev-list --count "HEAD..origin/$RELEASE_BRANCH")
if [[ "$AHEAD" != "0" || "$BEHIND" != "0" ]]; then
    echo "error: $RELEASE_BRANCH is out of sync with origin" \
         "($AHEAD ahead, $BEHIND behind). Pull/push first." >&2
    exit 1
fi

BUILD_DIR="$REPO_ROOT/build/release"
APP_NAME="Mojito"
APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
# Single DMG per release, named without a version suffix. The version is
# already encoded in the GitHub release tag (`/v$VERSION/Mojito.dmg`), so
# Sparkle still resolves a unique URL per release while the marketing site
# can keep linking to /releases/latest/download/Mojito.dmg.
DMG_PATH="$REPO_ROOT/dist/$APP_NAME.dmg"

mkdir -p "$BUILD_DIR" "$(dirname "$DMG_PATH")"

echo "→ Bumping version to $VERSION"
# Update marketing version (drives CFBundleShortVersionString).
sed -i '' -E "s/MARKETING_VERSION: \"[^\"]*\"/MARKETING_VERSION: \"$VERSION\"/" project.yml

# Auto-bump CURRENT_PROJECT_VERSION (drives CFBundleVersion + sparkle:version).
# Sparkle compares THIS field (not the marketing version) for upgrade decisions,
# so it must monotonically increase across releases.
CURRENT_BUILD=$(sed -nE 's/.*CURRENT_PROJECT_VERSION: "([0-9]+)".*/\1/p' project.yml)
NEW_BUILD=$((CURRENT_BUILD + 1))
sed -i '' -E "s/CURRENT_PROJECT_VERSION: \"[^\"]*\"/CURRENT_PROJECT_VERSION: \"$NEW_BUILD\"/" project.yml
echo "   marketing: $VERSION"
echo "   build:     $NEW_BUILD"

xcodegen generate

echo "→ Building Release"
xcodebuild \
    -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath "$BUILD_DIR" \
    DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Developer ID Application" \
    OTHER_CODE_SIGN_FLAGS="--timestamp --options runtime" \
    clean build

echo "→ Re-signing nested helpers (Sparkle XPC services + frameworks)"
# Xcode's SwiftPM build leaves Sparkle's helpers signed with Sparkle's
# distribution identity, not our Developer ID. Apple notarization rejects
# this. We re-sign every helper bottom-up with our Developer ID + a secure
# timestamp + hardened runtime.
#
# The order matters: deepest items first, then bundles that contain them.
# Signing the same path twice is idempotent — codesign just replaces.
SIGN_IDENTITY="Developer ID Application"
SPARKLE_FW="$APP_PATH/Contents/Frameworks/Sparkle.framework"
SPARKLE_VERSION="$SPARKLE_FW/Versions/B"

SPARKLE_HELPERS=(
    "$SPARKLE_VERSION/XPCServices/Downloader.xpc"
    "$SPARKLE_VERSION/XPCServices/Installer.xpc"
    "$SPARKLE_VERSION/Updater.app"
    "$SPARKLE_VERSION/Autoupdate"
    "$SPARKLE_FW"
)
for target in "${SPARKLE_HELPERS[@]}"; do
    if [[ -e "$target" ]]; then
        codesign --force --sign "$SIGN_IDENTITY" \
            --timestamp --options runtime \
            "$target"
    fi
done

# Catch-all: any other dylibs or frameworks SwiftPM produced.
while IFS= read -r -d '' target; do
    case "$target" in
        "$SPARKLE_FW"*) continue ;;
    esac
    codesign --force --sign "$SIGN_IDENTITY" \
        --timestamp --options runtime \
        "$target" >/dev/null 2>&1 || true
done < <(find "$APP_PATH/Contents/Frameworks" \
            \( -name "*.dylib" -o -name "*.framework" \) \
            -print0 2>/dev/null | sort -rz)

echo "→ Re-signing app shell"
codesign --force --sign "$SIGN_IDENTITY" \
    --timestamp --options runtime \
    --entitlements "$REPO_ROOT/Resources/Mojito.entitlements" \
    "$APP_PATH"

echo "→ Verifying code signature"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
spctl --assess --type execute --verbose "$APP_PATH" || {
    echo "warning: spctl pre-notarization assessment failed (expected on first run)"
}

echo "→ Creating DMG"
rm -f "$DMG_PATH"
create-dmg \
    --volname "$APP_NAME" \
    --window-pos 200 120 \
    --window-size 540 360 \
    --icon-size 96 \
    --icon "$APP_NAME.app" 140 180 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 400 180 \
    "$DMG_PATH" \
    "$APP_PATH"

echo "→ Notarizing"
xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "AC_PASSWORD" \
    --wait

echo "→ Stapling"
xcrun stapler staple "$DMG_PATH"

echo "→ Signing for Sparkle"
# Prefer the keychain-stored key (default for sign_update in Sparkle 2.x).
# Fall back to the file path if the user has explicitly exported a key.
if [[ -n "${SPARKLE_PRIVATE_KEY_PATH:-}" ]]; then
    SIGN_OUTPUT=$(./bin/sign_update -f "$SPARKLE_PRIVATE_KEY_PATH" "$DMG_PATH" 2>&1)
else
    SIGN_OUTPUT=$(./bin/sign_update "$DMG_PATH" 2>&1)
fi
echo "$SIGN_OUTPUT"
EDDSA_SIGNATURE=$(echo "$SIGN_OUTPUT" | sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p')
LENGTH=$(stat -f%z "$DMG_PATH")

if [[ -z "$EDDSA_SIGNATURE" ]]; then
    echo "error: could not parse Sparkle signature" >&2
    exit 1
fi

echo "→ Extracting release notes for v$VERSION from CHANGELOG.md"
# Pull the body of the `## v$VERSION` section (everything up to the next `##`).
# This fragment is the single source of truth for both the GitHub Release body
# and the Sparkle HTML notes, so the two can never drift apart.
CHANGELOG_FRAGMENT=$(mktemp)
# Stop at the next *version* heading, not any `## ` — the per-release body
# now uses `## New` / `## Fixed` section headings that must be captured.
awk -v header="## v$VERSION" '
    $0 == header { capture = 1; next }
    capture && /^## v[0-9]/ { exit }
    capture { print }
' "$REPO_ROOT/CHANGELOG.md" > "$CHANGELOG_FRAGMENT"
if [[ ! -s "$CHANGELOG_FRAGMENT" ]]; then
    echo "error: no '## v$VERSION' section found in CHANGELOG.md." >&2
    echo "       Add a '## v$VERSION' entry before releasing." >&2
    exit 1
fi

echo "→ Creating draft GitHub Release"
RELEASE_NOTES_FILE=$(mktemp)
{
    echo "## $APP_NAME $VERSION"
    echo ""
    cat "$CHANGELOG_FRAGMENT"
} > "$RELEASE_NOTES_FILE"

start_over() {
    echo "       Nothing is public. To start over:" >&2
    echo "         git reset --hard origin/$RELEASE_BRANCH" >&2
    echo "         scripts/release.sh $VERSION" >&2
}

# The target is a placeholder: the commit to tag doesn't exist until the bump
# is pushed, so it's set when the draft is published.
gh release create "v$VERSION" \
    --repo "$GITHUB_REPO" \
    --draft \
    --target "$RELEASE_BRANCH" \
    --title "v$VERSION" \
    --notes-file "$RELEASE_NOTES_FILE"

discard_draft() {
    gh release delete "v$VERSION" --repo "$GITHUB_REPO" --yes ||
        echo "warning: draft v$VERSION is still on $GITHUB_REPO; delete it before retrying." >&2
}

echo "→ Uploading DMG"
if ! GITHUB_REPO="$GITHUB_REPO" "$REPO_ROOT/scripts/upload_release_asset.sh" "$VERSION" "$DMG_PATH"; then
    discard_draft
    start_over
    exit 1
fi

# Land the version bump before tagging, so `v$VERSION` points at source that
# actually carries $VERSION. Deliberately after the build, notarize and upload
# steps: those are the ones that fail, and a failed run should leave no commit
# on $RELEASE_BRANCH.
echo "→ Committing version bump"
git -C "$REPO_ROOT" add project.yml "$APP_NAME.xcodeproj/project.pbxproj"
git -C "$REPO_ROOT" commit -q -m "Release v$VERSION"
if ! git -C "$REPO_ROOT" push --quiet origin "$RELEASE_BRANCH"; then
    echo "error: couldn't push the version bump." >&2
    discard_draft
    start_over
    exit 1
fi
RELEASE_SHA=$(git -C "$REPO_ROOT" rev-parse HEAD)

echo "→ Publishing GitHub Release"
if ! gh release edit "v$VERSION" \
    --repo "$GITHUB_REPO" \
    --target "$RELEASE_SHA" \
    --draft=false \
    --latest; then
    echo "error: v$VERSION is uploaded but still a draft. Publish it with:" >&2
    echo "         gh release edit v$VERSION --repo $GITHUB_REPO --target $RELEASE_SHA --draft=false --latest" >&2
    echo "       then run the appcast and Homebrew steps at the end of this script." >&2
    exit 1
fi

DOWNLOAD_URL="https://github.com/$GITHUB_REPO/releases/download/v$VERSION/$APP_NAME.dmg"

echo "→ Updating appcast.xml on gh-pages"
GH_PAGES_DIR=$(mktemp -d)
git clone --depth 1 --branch gh-pages "https://github.com/$GITHUB_REPO.git" "$GH_PAGES_DIR" || \
    (mkdir -p "$GH_PAGES_DIR" && cd "$GH_PAGES_DIR" && git init && git checkout -b gh-pages)

echo "→ Rendering release-notes HTML"
RELEASE_NOTES_URL="https://mojito.wells.ee/release-notes/$VERSION.html"
FULL_NOTES_URL="https://mojito.wells.ee/release-notes/history.html"
mkdir -p "$GH_PAGES_DIR/release-notes"
python3 "$REPO_ROOT/scripts/md_to_release_notes.py" \
    --title "$APP_NAME $VERSION" \
    < "$CHANGELOG_FRAGMENT" \
    > "$GH_PAGES_DIR/release-notes/$VERSION.html"

# Full version history → Sparkle's "Version history" link. Render every
# `## vX.Y.Z` section (skip the `# Changelog` intro, which is repo-internal).
echo "→ Rendering full version-history HTML"
awk '/^## v[0-9]/ { p = 1 } p' "$REPO_ROOT/CHANGELOG.md" \
    | python3 "$REPO_ROOT/scripts/md_to_release_notes.py" \
        --title "$APP_NAME — Version History" \
    > "$GH_PAGES_DIR/release-notes/history.html"

# Localized release notes. Translations live in release-notes-i18n/<locale>.md
# (same `## vX.Y.Z` structure as CHANGELOG.md). A locale is rendered only if it
# has a section for THIS version — otherwise Sparkle falls back to English. The
# rendered set is passed to update_appcast.py so the appcast gets xml:lang links.
echo "→ Rendering localized release notes"
I18N_DIR="$REPO_ROOT/release-notes-i18n"
# Locale list comes from translations.json — the single source of truth.
LOCALES="$(python3 -c 'import json,sys; print(" ".join(json.load(open(sys.argv[1]))["locales"]))' "$REPO_ROOT/scripts/translations.json")"
RENDERED_LOCALES=""
for loc in $LOCALES; do
    src="$I18N_DIR/$loc.md"
    [[ -f "$src" ]] || continue
    frag=$(awk -v header="## v$VERSION" '
        $0 == header { capture = 1; next }
        capture && /^## v[0-9]/ { exit }
        capture { print }
    ' "$src")
    [[ -n "$frag" ]] || continue
    mkdir -p "$GH_PAGES_DIR/release-notes/$loc"
    printf '%s\n' "$frag" \
        | python3 "$REPO_ROOT/scripts/md_to_release_notes.py" \
            --title "$APP_NAME $VERSION" --lang "$loc" \
        > "$GH_PAGES_DIR/release-notes/$loc/$VERSION.html"
    awk '/^## v[0-9]/ { p = 1 } p' "$src" \
        | python3 "$REPO_ROOT/scripts/md_to_release_notes.py" \
            --title "$APP_NAME — Version History" --lang "$loc" \
        > "$GH_PAGES_DIR/release-notes/$loc/history.html"
    RENDERED_LOCALES="$RENDERED_LOCALES $loc"
done
RENDERED_LOCALES=$(echo "$RENDERED_LOCALES" | xargs)
[[ -n "$RENDERED_LOCALES" ]] && echo "   localized: $RENDERED_LOCALES"

APPCAST="$GH_PAGES_DIR/appcast.xml"
python3 "$REPO_ROOT/scripts/update_appcast.py" \
    --appcast "$APPCAST" \
    --version "$VERSION" \
    --build "$NEW_BUILD" \
    --url "$DOWNLOAD_URL" \
    --length "$LENGTH" \
    --signature "$EDDSA_SIGNATURE" \
    --release-notes-url "$RELEASE_NOTES_URL" \
    --full-release-notes-url "$FULL_NOTES_URL" \
    --locales "$RENDERED_LOCALES"

cd "$GH_PAGES_DIR"
git add appcast.xml release-notes
git commit -m "Mojito $VERSION"
git push origin gh-pages

echo "→ Updating Homebrew cask"
# The release is already public by now, so a failure here warns rather than
# aborting — and re-running release.sh can't retry it (the tag exists).
if ! "$REPO_ROOT/scripts/update_homebrew_cask.sh" "$VERSION"; then
    echo "warning: Homebrew cask not updated. Retry with:" >&2
    echo "         scripts/update_homebrew_cask.sh $VERSION" >&2
fi

echo "✅ Released $APP_NAME $VERSION"
echo "   DMG:    $DMG_PATH"
echo "   GitHub: https://github.com/$GITHUB_REPO/releases/tag/v$VERSION"
