---
name: release
description: Ship a new Shelfie version end to end. Build, sign with Developer ID, notarize with Apple, publish the GitHub release with DMG and zip, update the Homebrew cask and the version in Info.plist. Use when asked to release, publish or ship a version.
---

# Release a new version of Shelfie

Ask before anything that writes to GitHub (push, `gh release create`). Building and notarizing locally is fine.

## Versions

Semantic versions, still 0.x (work in progress): bug fixes bump the last number (0.2.1), new features the
middle one (0.3.0). Check the current one with `gh release list --repo zeaiso/shelfie`.

## Steps

1. **Clean tree, tests green**
   ```bash
   git status --short && git fetch -q && git status -sb | head -1
   swift test
   ```
2. **Build, sign, notarize** (takes 5 to 10 minutes, run it in the background):
   ```bash
   ./release.sh 0.3.0
   ```
   It builds a universal app (arm64 and x86_64), signs with the Developer ID certificate from the keychain,
   notarizes the app and the DMG with the `shelfie` notarytool profile, staples both, and puts
   `dist/Shelfie-0.3.0.dmg` and `dist/Shelfie-0.3.0.zip` in `dist/`. At the end it updates
   `Casks/shelfie.rb` (version and sha256 of the zip) and `Support/Info.plist` (version).
3. **Check what a downloader gets**
   ```bash
   T=$(mktemp -d) && ditto -x -k dist/Shelfie-0.3.0.zip $T \
     && xattr -w com.apple.quarantine "0081;00000000;Safari;" $T/Shelfie.app \
     && spctl -a -vv $T/Shelfie.app            # want: accepted, Notarized Developer ID
   spctl -a -vv -t open --context context:primary-signature dist/Shelfie-0.3.0.dmg
   lipo -archs $T/Shelfie.app/Contents/MacOS/Shelfie   # want: x86_64 arm64
   ```
4. **Release notes**: write them to a temp file (see `writing-docs` for the tone). Sections:
   "What's new" with a bold lead per feature, "Smaller things", and "Install" (DMG steps plus the
   Homebrew lines). Only mention what changed since the last tag: `git log --oneline v0.2.0..HEAD`.
   Put the same notes, without "Install", at the top of `docs/changelog.md` and commit that before the release.
5. **Publish** (after the owner says yes):
   ```bash
   gh release create v0.3.0 dist/Shelfie-0.3.0.dmg dist/Shelfie-0.3.0.zip \
     --repo zeaiso/shelfie --target main --title "Shelfie 0.3.0" --notes-file NOTES.md
   ```
6. **Verify the upload matches the cask**, then commit and push the cask and Info.plist:
   ```bash
   curl -sL -o /tmp/z.zip https://github.com/zeaiso/shelfie/releases/download/v0.3.0/Shelfie-0.3.0.zip
   shasum -a 256 /tmp/z.zip; grep sha256 Casks/shelfie.rb      # must be equal
   git add Casks/shelfie.rb Support/Info.plist
   git commit -m "build: point the Homebrew cask at 0.3.0"
   git push origin main
   ```
7. **End to end check** with Homebrew (see the `homebrew` skill) and confirm the update feed:
   ```bash
   curl -s -A Shelfie https://api.github.com/repos/zeaiso/shelfie/releases/latest | grep tag_name
   ```

## When something fails

* `errSecInternalComponent` while signing: the login keychain is locked. The owner has to run
  `! security unlock-keychain ~/Library/Keychains/login.keychain-db` (it asks for the Mac password).
  If a dialog asks whether codesign may use the key, click Always Allow.
* "No Developer ID Application certificate found": the certificate is created on developer.apple.com
  (Certificates, plus, Developer ID Application, G2 Sub-CA) from a CSR made in Keychain Access,
  because Xcode wrongly says only the Account Holder may create it. Then double-click the .cer.
* Notary credentials missing: `xcrun notarytool store-credentials shelfie --apple-id <apple id> --team-id <team id>`
  with an app-specific password from account.apple.com. The owner runs this, never put the values in files.
* The first notarization of a team can take an hour; later ones take minutes.
* Local unsigned test build: `SIGN_IDENTITY=- SKIP_NOTARIZE=1 ./release.sh 0.0.0`.
