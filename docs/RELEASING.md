# Releasing Jerox

A release is a git tag. CI does the rest.

## Version numbers

- **Marketing version** (`CFBundleShortVersionString`) follows [Semantic Versioning](https://semver.org): `MAJOR.MINOR.PATCH`. It comes from the tag (`v1.2.3` ships as `1.2.3`).
- **Build number** (`CFBundleVersion`) is the commit count (`git rev-list --count HEAD`), so every build is larger than the last.
- Settings shows both at the bottom of the sidebar.

## Cut a release

1. Move the items under **Unreleased** in [CHANGELOG.md](../CHANGELOG.md) into a new version section.
2. Commit, then tag and push:

   ```sh
   git tag v0.2.0
   git push origin v0.2.0
   ```

3. The **Release** workflow runs `make test`, builds with `scripts/release.sh`, and publishes a GitHub Release with:
   - `Jerox-0.2.0.dmg`: open it and drag Jerox into Applications.
   - `Jerox-0.2.0.pkg`: the macOS Installer; installs to `/Applications`.
   - `Jerox-0.2.0.zip` and `appcast.xml`: Sparkle in-app updates. See [AUTO_UPDATES.md](AUTO_UPDATES.md).
   - `Jerox-0.2.0.sha256`: checksums.

## Build a release locally

```sh
make dmg VERSION=0.2.0      # or: scripts/release.sh 0.2.0
```

Output goes to `dist/` (git-ignored).

## Signing and notarization

Without a certificate the app is signed ad hoc. macOS then asks people to confirm the first launch (Control-click Jerox, choose Open). To ship a release that opens without that prompt, set these before `scripts/release.sh`:

| Variable | Value |
|---|---|
| `SIGN_IDENTITY` | `Developer ID Application: Your Name (TEAMID)`. Signs the app with the hardened runtime. |
| `INSTALLER_IDENTITY` | `Developer ID Installer: Your Name (TEAMID)`. Signs the `.pkg`. |
| `NOTARY_PROFILE` | A profile saved with `xcrun notarytool store-credentials`. Notarizes and staples the `.dmg` and `.pkg`. |

The entitlements in `Config/Jerox.entitlements` keep the microphone, camera, calendar, reminders and Apple events working under the hardened runtime. A new permission needs one there too: debug builds work without it.

## Downloadable features

`Packs/<id>` holds each feature that is not inside the app. `scripts/packs.sh` (or `make packs`) builds one zip per feature and processor into `build/packs`, with `packs.json` listing size and SHA-256. `release.sh` does this for both processors, signs the code with `SIGN_IDENTITY`, signs `packs.json` with the Sparkle key, and puts everything in `dist/`, so the release workflow uploads it with the app.

- Release builds read `packs.json` from the latest GitHub release and refuse it without a valid signature. Because they use the hardened runtime, macOS also refuses code from another team.
- Debug builds read `build/packs` of the same checkout, unsigned.
- App and feature talk only through `Jerox/Packs/PackInterface.swift`. Raise `packInterface` when a change there breaks installed features; older ones are then offered as a new download.
- macOS cannot unload code: an update to a feature already in use starts at the next launch.
- To add a feature: a folder in `Packs/` with a `PackRoot` view, its shared sources in `extra()` in `scripts/packs.sh`, and an entry in `Pack.all`.

## The disk image window

The window layout (icon positions, background) is saved in `installer/dmg-DS_Store`, so CI builds the same window without Finder. To change it, edit `installer/make-background.py`, run it, then rebuild the layout once on a Mac:

```sh
python3 installer/make-background.py
RELAYOUT=1 scripts/release.sh 0.0.0
```

macOS may ask to let Terminal control Finder the first time.
