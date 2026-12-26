# Releasing VieTyper

Everything runs locally on this Mac: no CI secrets. Build and sign here, upload by hand to
admin.dangkhoabach.vn, and Sparkle inside the installed app picks the new version up from
`updates.dangkhoabach.vn/vietyper/appcast.xml`.

Builds are signed with an **Apple Development** certificate (a free Personal Team, Team ID
`83829K9Z69`), not Developer ID, and are not notarized. On another Mac the first launch needs
System Settings › Privacy & Security › **Open Anyway**.

## What that means for an input method

An input method is a second bundle, and the system starts it by itself, with nobody there to
answer a question about a downloaded app. This was measured on macOS 27.3 with a disk image
marked as downloaded, before the first release:

- macOS blocks the first launch of the app. After **Open Anyway** it opens, and the approval
  is written on every file in the app, the input method inside it included.
- The app copies the input method into `~/Library/Input Methods` and takes the mark of a
  downloaded file (`com.apple.quarantine`) off the copy. The input method then starts from
  where it was installed, and no second approval is asked for.
- A copy that keeps the mark starts too, but macOS runs it from a temporary read-only copy of
  itself (App Translocation). That is why the mark is taken off.

The steps a user takes are in the README, under Install. If Gatekeeper changes, measure this
again before a release: `Tools/HostTests` types into the lab window once the input method is
selected.

## Why the certificate matters

`release.sh` checks the app, the input method and the Sparkle framework against one Team ID.
Ad-hoc signing would give every build a new identity. Keep to this team: a release signed by
another one would be a different app and a different input method to the system.

### Renewing the certificate

An Apple Development certificate is valid for one year. Before it expires:

1. Xcode › Settings › Accounts › the Personal Team › Manage Certificates › **+ Apple
   Development**.
2. Put the new certificate's name in `Local.xcconfig` (`CODE_SIGN_IDENTITY`). The Team ID stays
   the same.
3. Release as usual, then install that build here and check that the input method still starts
   and types.

Whether a copy signed with an expired certificate keeps launching is not known yet; check it on
this Mac when the date comes.

## One-time setup

1. **Signing** — `Local.xcconfig` (gitignored) with `CODE_SIGN_IDENTITY = Apple Development: …`
   and `DEVELOPMENT_TEAM = 83829K9Z69`; see `Local.xcconfig.example`.
2. **Sparkle EdDSA key pair** — already generated under the `vietyper` Keychain account;
   `SUPublicEDKey` in `VieTyperApp/Info.plist` is its public half. Only if it ever has to be
   regenerated (the first `release.sh` run downloads the tools):
   ```bash
   .sparkle-tools/2.11.1/bin/generate_keys --account vietyper
   ```
   `--account` is required: without it the tools fall back to the default account and sign
   with another app's key. A new key pair means every installed copy rejects the next update.
3. **`create-dmg`** — `brew install create-dmg`.

`Info.plist` does not set `SUEnableAutomaticChecks`: Sparkle asks on the second launch whether
to check automatically, and Settings › Updates reads and writes that answer.

## Cutting a release

```bash
./scripts/release.sh
```

It checks the identity in `Local.xcconfig`, `create-dmg` and the two Sparkle keys in
`Info.plist`, then prompts for the version (Enter keeps the current one) and writes it into
`CFBundleShortVersionString` and `CFBundleVersion` of both the app and the input method, and
the date into `AppReleaseDate`. Then:

1. `swift test` (Core) and the app tests.
2. Release build, universal arm64 + x86_64, in a temporary DerivedData, signed by Xcode with
   the identity in `Local.xcconfig`.
3. Checks: the signature of the whole bundle and of the input method; Team ID and Hardened
   Runtime on the app, the input method and the Sparkle framework; both architectures in the
   app and in the input method; the input method's entitlements against the list in the script
   (sandbox on, its connection name, read access to the settings folder, nothing else, so no
   network); no `get-task-allow`.
4. One copy per chip (`ditto --arch`). The app is signed again after thinning, with the same
   identity, entitlements and flags: `Contents/Library/Input Methods` is not a place where a
   signature looks for code, so the app seals the input method's files by their content, and a
   thinned executable no longer matches that seal. The input method's own signature is per
   slice and is only verified.
5. For each chip a DMG, signed for Sparkle under the `vietyper` account.

Output lands in `release-output/<version>/` (gitignored): a `.dmg` and `.sig` per chip
(`-AppleSilicon`, `-Intel`).

The version must be `MAJOR.MINOR.PATCH` and not lower than the current one, since Sparkle never
offers a lower one. If anything fails after the version was written, both `Info.plist` files
are restored. Commit the version change afterwards (`+ Release +`), and tag that commit.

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
- **Sparkle is pinned to an exact version** (`2.11.1`), and `Package.resolved` is committed.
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
and write the English release notes, then an Install paragraph (drag to Applications, **Open
Anyway** on first launch, **Install Input Method** in the app, and **Check for Updates…** for an
installed copy) and each DMG's SHA-256. Attach the same two DMGs that went to the admin panel, not a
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
