#!/bin/bash
# Publishes one version in the order MacPacker's CI uses: Developer ID build, ZIP, EdDSA
# signature, GitHub Release (with an Announcements discussion), then the appcast last,
# because its new item downloads from that release. The appcast goes to both feeds:
# the gist (external, like MacPacker's S3) and appcast.xml in the repo (raw.githubusercontent.com).
#
# Usage: scripts/release.sh <version>            e.g. scripts/release.sh 1.0.1
# Optional: NOTARY_PROFILE=<notarytool keychain profile> notarizes the app. Sparkle updates
# work without it; a Homebrew or browser install then needs "Open Anyway" once.
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
VERSION=${1:?usage: scripts/release.sh <version>}
TAG="v$VERSION"
IFS=. read -r major minor patch <<<"$VERSION"
BUILD=$((major * 10000 + minor * 100 + patch))

# The repository's current owner, like $GITHUB_REPOSITORY in MacPacker's CI. The API follows
# the transfer redirect, so after the move new builds and new appcast items use the new owner.
SLUG=$(gh api "repos/$ORIGINAL_OWNER/$REPO" --jq .full_name)
APP="build/export/$REPO.app"
ZIP="build/${REPO}_$TAG.zip"

xcodegen generate --quiet
rm -rf "build/$REPO.xcarchive" build/export
xcodebuild -project "$REPO.xcodeproj" -scheme "$REPO" -configuration Release -quiet \
  -derivedDataPath build/dd -clonedSourcePackagesDirPath build/spm \
  -archivePath "build/$REPO.xcarchive" archive \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
  TL_FEED_URL="$FEED_URL" TL_ED_PUBLIC_KEY="$ED_PUBLIC_KEY" TL_REPO_SLUG="$SLUG"
cat >build/ExportOptions.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>manual</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath "build/$REPO.xcarchive" -exportPath build/export \
  -exportOptionsPlist build/ExportOptions.plist -quiet

if [ -n "${NOTARY_PROFILE:-}" ]; then
  ditto -c -k --keepParent "$APP" build/notarize.zip
  xcrun notarytool submit build/notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
fi
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
SIGNATURE=$(build/spm/artifacts/sparkle/Sparkle/bin/sign_update --account "$KEY_ACCOUNT" "$ZIP")

gh release create "$TAG" "$ZIP" --repo "$SLUG" --title "$TAG" \
  --notes "TransferLab $VERSION, built for $SLUG." --discussion-category Announcements

cat >build/item.xml <<EOF
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/$SLUG/releases/download/$TAG/$(basename "$ZIP")" $SIGNATURE type="application/octet-stream"/>
    </item>
EOF
sed -i '' '/<!-- items/r build/item.xml' appcast.xml
git add appcast.xml
git commit -qm "Appcast: $TAG"
git push -q # through the old remote URL after the transfer: tests the git redirect
gh gist edit "$GIST_ID" --filename appcast.xml appcast.xml

echo "Released $TAG for $SLUG. Both feeds are CDN-cached: allow about 5 minutes before checking for updates."
