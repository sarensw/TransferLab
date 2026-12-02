#!/bin/bash
# Probes every kind of URL that installed apps, Homebrew, READMEs and scripts hold for a
# repository, always through the ORIGINAL owner. Run it before the transfer as a baseline and
# again after it: "hops" grows by one where GitHub redirects.
#
# Usage: scripts/check-links.sh [owner] [repo]       defaults: ORIGINAL_OWNER and REPO
# Other repositories (MacPacker on move day) via CHECK_* overrides:
#   CHECK_FEED=https://macpacker-releases.s3.eu-central-1.amazonaws.com/appcast.xml \
#   CHECK_RAW="README.md assets/AppIcon-iOS-Default-1024x1024@1x.png" CHECK_BLOB=README.md \
#   CHECK_CASK=macpacker scripts/check-links.sh sarensw MacPacker
# Exit status: number of failed checks.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
source config.env
OWNER=${1:-$ORIGINAL_OWNER}
NAME=${2:-$REPO}
FEED=${CHECK_FEED:-${FEED_URL:-}}
RAW=${CHECK_RAW:-appcast.xml assets/logo.png}
BLOB=${CHECK_BLOB:-PRIVACY.md}
CASK=${CHECK_CASK:-$ORIGINAL_OWNER/transferlab/transferlab}
R="https://github.com/$OWNER/$NAME"
# GitHub answers plain curl with 404 on old-owner issue pages; browsers get the 301.
BROWSER='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15'
fails=0

result() { # <PASS|FAIL|SKIP> <label> <detail>
  [ "$1" = FAIL ] && fails=$((fails + 1))
  printf '%-4s  %-28s %s\n' "$1" "$2" "$3"
}

check() { # <label> <url> [user-agent]  follows redirects, like Sparkle and Homebrew
  local out code hops final s=FAIL
  out=$(curl -sS -o /dev/null -L --max-redirs 10 -A "${3:-curl/8}" -w '%{http_code} %{num_redirects} %{url_effective}' "$2" 2>&1)
  read -r code hops final <<<"$out"
  [ "$code" = 200 ] && s=PASS
  result "$s" "$1" "$code hops=$hops ${final%%\?*}"
}

TAG=$(gh api "repos/$OWNER/$NAME/releases/latest" --jq .tag_name) || { echo "No release found for $OWNER/$NAME" >&2; exit 1; }
ZIP="${NAME}_$TAG.zip"
echo "$OWNER/$NAME resolves to $(gh api "repos/$OWNER/$NAME" --jq .full_name), latest release $TAG"
echo

check "web: repository" "$R" "$BROWSER"
check "web: blob/main/$BLOB" "$R/blob/main/$BLOB" "$BROWSER"
check "web: issues/new + query" "$R/issues/new?assignees=&labels=bug&projects=&template=bug_report.md&title=" "$BROWSER"
check "web: issue #1" "$R/issues/1" "$BROWSER"
check "web: discussions" "$R/discussions" "$BROWSER"
check "web: releases/latest" "$R/releases/latest" "$BROWSER"
check "download: release asset" "$R/releases/download/$TAG/$ZIP"
check "download: latest asset" "$R/releases/latest/download/$ZIP"
check "download: source tarball" "$R/archive/refs/tags/$TAG.tar.gz"
for f in $RAW; do check "raw: $f" "https://raw.githubusercontent.com/$OWNER/$NAME/main/$f"; done
check "api: repository" "https://api.github.com/repos/$OWNER/$NAME"
check "api: latest release" "https://api.github.com/repos/$OWNER/$NAME/releases/latest"

title=$(curl -sS "https://img.shields.io/github/downloads/$OWNER/$NAME/total" | sed -nE 's/.*<title>([^<]*)<\/title>.*/\1/p')
if [[ $title =~ [0-9] ]]; then result PASS "badge: shields downloads" "$title"; else result FAIL "badge: shields downloads" "${title:-no title}"; fi

if head=$(git ls-remote "$R.git" HEAD 2>&1); then result PASS "git: https ls-remote" "${head:0:12}"; else result FAIL "git: https ls-remote" "$head"; fi
if ssh -o BatchMode=yes -o ConnectTimeout=5 -T git@github.com 2>&1 | grep -q 'successfully authenticated'; then
  if head=$(git ls-remote "git@github.com:$OWNER/$NAME.git" HEAD 2>&1); then result PASS "git: ssh ls-remote" "${head:0:12}"; else result FAIL "git: ssh ls-remote" "$head"; fi
else
  result SKIP "git: ssh ls-remote" "no SSH key for github.com"
fi

# Every enclosure of the feed, as written: what an installed copy downloads. HEAD through all
# hops, then the last hop's status and content-length must match the appcast's length.
check "feed: appcast" "$FEED"
while read -r url len; do
  headers=$(curl -sSIL "$url" 2>&1)
  code=$(grep -i '^HTTP/' <<<"$headers" | tail -1 | awk '{print $2}')
  got=$(grep -i '^content-length:' <<<"$headers" | tail -1 | tr -dc '0-9')
  hops=$(($(grep -ci '^HTTP/' <<<"$headers") - 1))
  if [ "$code" = 200 ] && [ "$got" = "$len" ]; then
    result PASS "feed: enclosure" "hops=$hops ${url#https://github.com/}"
  else
    result FAIL "feed: enclosure" "$url: $code, $got of $len bytes"
  fi
done < <(curl -sS "$FEED" | grep -o '<enclosure [^>]*>' | while read -r e; do
  echo "$(sed -E 's/.* url="([^"]*)".*/\1/' <<<"$e") $(sed -E 's/.* length="([0-9]*)".*/\1/' <<<"$e")"
done)

if brew info --cask "$CASK" >/dev/null 2>&1; then
  if out=$(brew fetch --cask --force "$CASK" 2>&1); then
    result PASS "brew: fetch cask url" "$(brew cat --cask "$CASK" | sed -nE 's/^  url "([^"]+)".*/\1/p')"
  else
    result FAIL "brew: fetch cask url" "$(tail -1 <<<"$out")"
  fi
  # --autobump: livecheck skips casks BrewTestBot bumps (macpacker is one) unless asked.
  out=$(brew livecheck --autobump --cask "$CASK" 2>&1)
  if [[ $out == *"==>"* ]]; then result PASS "brew: livecheck" "$out"; else result FAIL "brew: livecheck" "${out:-no output}"; fi
else
  result SKIP "brew: cask" "no cask $CASK (scripts/cask.sh writes the TransferLab one)"
fi

echo
echo "$fails failed"
exit "$fails"
