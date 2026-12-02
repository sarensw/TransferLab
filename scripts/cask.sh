#!/bin/bash
# Writes the TransferLab cask into a local tap, shaped like homebrew-cask's macpacker.rb:
# url on github.com/<owner>/..., livecheck on the external feed, auto_updates.
#
# Usage: scripts/cask.sh <version> [owner-in-url]
#   owner defaults to the ORIGINAL owner, i.e. a cask nobody updated after the move
#   (what BrewTestBot's version bumps keep producing). Pass the new owner to test the fixed cask.
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
VERSION=${1:?usage: scripts/cask.sh <version> [owner-in-url]}
OWNER=${2:-$ORIGINAL_OWNER}
TAP="$ORIGINAL_OWNER/transferlab"

brew tap-new --no-git "$TAP" >/dev/null 2>&1 || true
DIR="$(brew --repository "$TAP")/Casks"
mkdir -p "$DIR"
SHA=$(curl -fsSL "https://github.com/$OWNER/$REPO/releases/download/v$VERSION/${REPO}_v$VERSION.zip" | shasum -a 256 | cut -d' ' -f1)
cat >"$DIR/transferlab.rb" <<EOF
cask "transferlab" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/$OWNER/$REPO/releases/download/v#{version}/${REPO}_v#{version}.zip"
  name "TransferLab"
  desc "Repository transfer test app"
  homepage "https://github.com/$OWNER/$REPO"

  livecheck do
    url "$FEED_URL"
    strategy :sparkle, &:short_version
  end

  auto_updates true
  depends_on macos: :sonoma

  app "TransferLab.app"

  uninstall quit: "$BUNDLE_ID"
end
EOF
echo "Wrote $DIR/transferlab.rb ($VERSION, url owner $OWNER)"
echo "Install: brew install --cask $TAP/transferlab"
