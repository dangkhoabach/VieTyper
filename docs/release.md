# Releasing VieTyper

Everything runs locally on this Mac: no CI secrets. Build, sign and notarize here, upload by
hand to admin.dangkhoabach.vn, and Sparkle inside the installed app picks the new version up
from the appcast the admin panel writes.

**No release can be made yet.** A release is signed with a **Developer ID Application**
certificate and notarized by Apple, and both need a membership of the Apple Developer Program,
which this project does not have yet. `scripts/release.sh` stops with a message saying so
before it builds anything. Until then VieTyper runs only where it was built:
`scripts/install-local.sh`.

Because of that, `release.sh` has never run past its first checks. The signing, notarization
and DMG steps below are written from Apple's and Sparkle's documentation and from the release
scripts of the maintainer's other apps; the first real release is their first test. Expect to
fix things then, and correct this file.

## Why Developer ID and notarization

An input method handles every key typed. Nobody should have to override Gatekeeper to install
one, and a signature Apple has checked is the least a user can ask of it. So there is no
"Open Anyway" release of VieTyper: without the certificate there is no release.

Keep to one Team ID from the first release on, and write it into `release.sh` as a check once
it is known.

## One-time setup

Not done yet, in this order:

1. **Developer ID Application certificate** — Xcode › Settings › Accounts › the team › Manage
   Certificates › **+ Developer ID Application**. `release.sh` finds it in the Keychain by that
   name; with more than one, set `DEVELOPER_ID` to the full name of the one to use.
2. **Notary credentials** — an app-specific password for the Apple ID, saved under the profile
   name `release.sh` uses:
   ```bash
   xcrun notarytool store-credentials vietyper-notary --apple-id <apple id> --team-id <team id>
   ```
3. **Sparkle EdDSA key pair** — under its own Keychain account, with `generate_keys` from
   Sparkle's release archive (`Sparkle-2.10.0.tar.xz`, in `bin/`):
   ```bash
   bin/generate_keys --account vietyper
   ```
   `--account` is required: without it the tools fall back to the default account and sign
   with another app's key. The public half goes into `VieTyperApp/Info.plist` as
   `SUPublicEDKey`, next to `SUFeedURL`; `release.sh` refuses to build while either is missing.
   A new key pair later means every installed copy rejects the next update.
4. **`create-dmg`** — `brew install create-dmg`.

Day-to-day builds keep using `Local.xcconfig` (gitignored), with an ad-hoc or Apple Development
identity; see `Local.xcconfig.example`. The release does not read its identity from there.

## Cutting a release

```bash
./scripts/release.sh
```

It checks the certificate, the notary credentials, `create-dmg` and the two Sparkle keys in
`Info.plist`, then prompts for the version (Enter keeps the current one) and writes it into
`CFBundleShortVersionString` and `CFBundleVersion` of both the app and the input method. Then:

1. `swift test` (Core) and the app tests.
2. Release build, universal arm64 + x86_64, in a temporary DerivedData.
3. Everything is signed again with the Developer ID, the Hardened Runtime and a timestamp from
   Apple, from the inside out: Sparkle's helpers, the Sparkle framework, the input method, the
   app. The build itself is signed with the identity in `Local.xcconfig`, and Sparkle's helpers
   with whatever they were built with, neither of which notarization accepts.
4. Checks: the signature of the whole bundle; Developer ID, Team ID, Hardened Runtime and
   timestamp on each signed piece; both architectures in the app and in the input method; and
   the input method's entitlements against the list in the script (sandbox on, its connection
   name, read access to the settings folder, nothing else, so no network).
5. One copy per chip (`ditto --arch`), and for each: a DMG, signed, sent to Apple's notary
   service, stapled, checked with Gatekeeper (`spctl`), and only then signed for Sparkle under
   the `vietyper` account, because stapling changes the file.

Output lands in `release-output/<version>/` (gitignored): a `.dmg` and `.sig` per chip
(`-AppleSilicon`, `-Intel`).

The version must be `MAJOR.MINOR.PATCH` and not lower than the current one, since Sparkle never
offers a lower one. If anything fails after the version was written, both `Info.plist` files
are restored. Commit the version change afterwards (`+ Release +`), and tag that commit.

The ticket is stapled to the DMG, not to the app inside it: the first launch of a copy dragged
out of the DMG asks Apple's servers once. If that turns out to matter, notarize and staple the
app before the DMG is made.

If Apple refuses a DMG, the script prints the notary service's log, which names each file it
refused and why.

## Build settings worth knowing

- `Local.xcconfig` is the base configuration of both build configurations, so the build fails
  until it exists rather than silently picking an identity.
- The scheme `VieTyperApp` builds the input method first and copies it into the app at
  `Contents/Library/Input Methods/VieTyperIM.app`, signed on copy. The app installs that copy
  into `~/Library/Input Methods`, the only place besides `/Library/Input Methods` macOS takes
  an input method from.
- `ENABLE_HARDENED_RUNTIME` is `YES` for Release only, on both targets.
- `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` for Release: Xcode otherwise injects
  `get-task-allow` into Manual-signed builds.
- The input method's entitlements: `app-sandbox`, the Mach name applications reach it by
  (`temporary-exception.mach-register.global-name`), and read-only access to the app's settings
  folder. A new entitlement there must also be added to the list in `release.sh`, and to
  `SECURITY.md` when it changes what the input method can reach. It must never get a network
  entitlement.
- **Sparkle is pinned to an exact version** (`2.10.0`), and `Package.resolved` is committed.
  Bumping it is a deliberate edit that comes with reading Sparkle's release notes, and with
  updating `SPARKLE_VERSION` and `SPARKLE_SHA256` in `release.sh`. Only the app links Sparkle;
  the input method links nothing but `VieTyperCore`.
- `SWIFT_EMIT_LOC_STRINGS = YES`: the compiler emits the exact runtime keys for interpolated
  strings, or catalog entries never match at runtime.

## Uploading a release

Go to **admin.dangkhoabach.vn → Apps**, use "Publish new app" for the first release (slug
`vietyper`) or "Republish" afterwards, tick macOS (Apple Silicon) and macOS (Intel), then upload:

| Platform | Installer file | Sparkle signature (.sig) |
|---|---|---|
| macOS (Apple Silicon) | `VieTyper-<version>-AppleSilicon.dmg` | `VieTyper-<version>-AppleSilicon.dmg.sig` |
| macOS (Intel) | `VieTyper-<version>-Intel.dmg` | `VieTyper-<version>-Intel.dmg.sig` |

Leave the Tauri-format "Updater bundle"/"Signature" fields empty. The admin panel writes the
appcast `SUFeedURL` points at. Compare the SHA-256 the script printed with the uploaded file:
the DMG and the signature are two separate fields, and a mismatch makes every client reject the
update with an error that points nowhere near the cause.

## Tag and GitHub release

Once the DMGs are on the admin panel, tag the commit that set the version (never a later
commit) and publish a GitHub release from that tag:

```bash
git tag v<version> <commit>
git push origin v<version>
```

On github.com/dangkhoabach/VieTyper/releases/new pick that tag, title it `VieTyper <version>`
and write the English release notes, then an Install paragraph (drag to Applications, open
VieTyper once so that it installs the input method, and **Check for Updates…** for an installed
copy) and each DMG's SHA-256. Attach the same two DMGs that went to the admin panel, not a
rebuild, and check that the SHA-256 GitHub shows for each asset matches.

## Installing locally

```bash
./scripts/install-local.sh
```

Builds a Release copy signed with the identity in `Local.xcconfig`, quits the running app,
copies `VieTyper.app` into `/Applications` and the input method it carries into
`~/Library/Input Methods`, stops the running input method so that macOS starts the new copy at
the next key, and opens the app. The temporary build is unregistered from Launch Services and
deleted, so the installed copies are the only ones the system knows.
