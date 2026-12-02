<p align="center">
  <img src="https://raw.githubusercontent.com/sarensw/TransferLab/main/assets/logo.png" alt="TransferLab" width="64">
</p>

<p align="center">
  <a href="https://github.com/sarensw/TransferLab/releases"><img alt="Total downloads" src="https://img.shields.io/github/downloads/sarensw/TransferLab/total?style=flat-square"></a>
  <a href="https://github.com/sarensw/TransferLab/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/sarensw/TransferLab?style=flat-square"></a>
</p>

# TransferLab

A throwaway macOS app for testing what happens to a Sparkle-updated, Homebrew-installed app when its GitHub repository moves from a personal account to an organization. Every URL in this README, in the app and in its appcast names the original owner on purpose: those are the links the test checks after the move.

| Piece | Here | MacPacker |
|---|---|---|
| Update feed | secret gist (`FEED_URL` in `config.env`); switchable in the app to `appcast.xml` in this repo via raw.githubusercontent.com | S3, outside the repo |
| Update downloads | `releases/download/vX/TransferLab_vX.zip` | `releases/download/vX/MacPacker_vX.zip` |
| Sparkle | 2.10.0, sandboxed, installer launcher service, EdDSA | same |
| Homebrew | local tap `sarensw/transferlab`: url on github.com, livecheck on the feed | homebrew-cask `macpacker` |
| CI gates | `.github/workflows/transfer-probe.yml` | `github.repository == 'sarensw/MacPacker'`, `author_association` |

## Scripts

- `scripts/bootstrap.sh`: one-time setup under the original owner. Key, gist feed, this repo, releases v1.0.0 and v1.0.1, local Homebrew tap.
- `scripts/release.sh <version>`: build, sign, release, then update both feeds. After the move it publishes from the new owner.
- `scripts/cask.sh <version> [owner]`: write the local cask. Without an owner the url keeps the original owner, like a cask nobody updated.
- `scripts/check-links.sh`: check every link type through the original owner. Run it before and after the move.

Needs Xcode, XcodeGen, gh, Homebrew and a Developer ID Application certificate for `TEAM_ID` in `config.env`. Set `NOTARY_PROFILE` to notarize, so installs from Homebrew or the browser open without "Open Anyway".
