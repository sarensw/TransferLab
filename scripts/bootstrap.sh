#!/bin/bash
# One-time setup under the ORIGINAL owner, before any transfer. Creates:
#   - a Sparkle EdDSA key in its own keychain account (MacPacker's key is not touched)
#   - a secret gist as the external feed (does not move with the repo, like MacPacker's S3)
#   - the public repo with discussions, issue #1, a star, a secret, a variable and
#     MacPacker's "Release Tags Protection" ruleset
#   - releases v1.0.0 and v1.0.1, and the local Homebrew tap at v1.0.0
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
SLUG="$ORIGINAL_OWNER/$REPO"
if gh repo view "$SLUG" >/dev/null 2>&1; then
  echo "$SLUG already exists." >&2
  exit 1
fi

xcodegen generate --quiet
xcodebuild -resolvePackageDependencies -project "$REPO.xcodeproj" -clonedSourcePackagesDirPath build/spm -quiet
BIN=build/spm/artifacts/sparkle/Sparkle/bin
"$BIN/generate_keys" --account "$KEY_ACCOUNT" >/dev/null
ED_PUBLIC_KEY=$("$BIN/generate_keys" --account "$KEY_ACCOUNT" -p)

GIST_ID=$(basename "$(gh gist create --desc "$REPO appcast (external feed)" appcast.xml)")
FEED_URL="https://gist.githubusercontent.com/$ORIGINAL_OWNER/$GIST_ID/raw/appcast.xml"
printf 'ED_PUBLIC_KEY=%s\nGIST_ID=%s\nFEED_URL=%s\n' "$ED_PUBLIC_KEY" "$GIST_ID" "$FEED_URL" >>config.env

git init -q -b main
git add -A
git commit -qm "TransferLab"
gh repo create "$SLUG" --public --source . --push \
  --description "Test app for a repository transfer: Sparkle, GitHub Releases, Homebrew"
ID=$(gh api "repos/$SLUG" --jq .id)
sed -i '' "s/__REPO_ID__/$ID/" .github/workflows/transfer-probe.yml
git commit -qam "Probe: gate on repository id $ID"
git push -q

gh repo edit "$SLUG" --enable-discussions
gh secret set TRANSFER_PROBE_SECRET --repo "$SLUG" --body "set-before-transfer"
gh variable set TRANSFER_PROBE_VAR --repo "$SLUG" --body "set-before-transfer"
gh issue create --repo "$SLUG" --title "Transfer probe" --body "Target of the in-app 'Issue #1' link." >/dev/null
gh api -X PUT "user/starred/$SLUG"
gh api -X POST "repos/$SLUG/rulesets" --input - >/dev/null <<EOF
{"name": "Release Tags Protection", "target": "tag", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["refs/tags/v[0-9]*.[0-9]*.[0-9]*"], "exclude": ["refs/tags/v*-beta.*"]}},
 "rules": [{"type": "deletion"}, {"type": "non_fast_forward"}, {"type": "creation"}, {"type": "update"}],
 "bypass_actors": [{"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always"},
                   {"actor_id": $(gh api user --jq .id), "actor_type": "User", "bypass_mode": "always"}]}
EOF

scripts/release.sh 1.0.0
scripts/release.sh 1.0.1
scripts/cask.sh 1.0.0
echo "Done: https://github.com/$SLUG"
