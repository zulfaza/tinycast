# Release

How a build reaches a user. The local development loop is in [development.md](development.md);
the signing identity itself is in [signing.md](signing.md).

## Packaging a DMG locally

```sh
./Scripts/build-dmg.sh            # -> build/Tinycast-<version>.dmg (version from the app bundle)
./Scripts/build-dmg.sh 0.5.7      # -> build/Tinycast-0.5.7.dmg
```

It builds a Release `Tinycast.app` signed with `Tinycast Self-Signed` and packs it with
`Scripts/make-dmg.sh`, which CI uses too. Official per-channel releases are built by CI, below.

The DMG opens as a styled install window: the Applications folder on the left, the app on the right
and an arrow between them. `make-dmg.sh` mounts a writable image, and `Scripts/dmg-layout.swift`
draws the background and writes the volume's `.DS_Store` directly, so packaging never scripts
Finder and runs the same on a headless runner. Finder picks the label colour from the pixels behind
each name, so the light pills under the labels make it draw dark text. The `.DS_Store` bookmark to
the background names the image's own volume, so the layout must happen on the mounted image, not
on the staging folder.

## Signing & Gatekeeper

Both local builds and CI releases sign with the same stable `Tinycast Self-Signed` identity, not an
Apple Developer ID — so macOS quarantines a directly-downloaded DMG. The Homebrew cask strips that
automatically; direct downloaders run `xattr -dr com.apple.quarantine "…/Tinycast.app"` once. Full
details in [signing.md](signing.md).

## How the in-app updater consumes a release

Both channels publish two assets from one Apple silicon build. People install
`Tinycast-<version>.dmg`. The updater downloads `Tinycast-<version>.zip`. The workflow uses
`ditto -c -k --keepParent --sequesterRsrc` to preserve the app’s code signature, because the updater
refuses any bundle whose signature does not prove it is ours.

The updater checks three things before offering a release.

- **The zip name matches the version.** For example, `v0.3.0-beta.2` needs `Tinycast-0.3.0-beta.2.zip`.
- **The tag parses as `vMAJOR.MINOR.PATCH` or `vMAJOR.MINOR.PATCH-beta.N`,** and agrees with the
  `prerelease` flag. A tag of any other shape is treated as mis-published and skipped.
- **It is not a draft.**

**Both casks declare `auto_updates true`.** That is Homebrew's flag for an app that manages its own
version, and it is what keeps `brew update && brew upgrade` from fighting an app that updated itself:
brew never reports Tinycast outdated, never re-downloads it, and never rolls a self-updated copy back.
Removing that line would reintroduce exactly those three problems. See
[features/updates.md](features/updates.md).

## Pull request review

There is no CI workflow and no automated reviewer, so the whole bar in
[testing.md](testing.md#definition-of-done) is run locally before a PR is opened.

## Releasing

`.github/workflows/release.yml` builds and publishes the release on GitHub Actions.
Choose **Actions** → **Release** → **Run workflow**, select `main`, and set the channel and version.

- **channel**: `beta` or `stable`. Each builds a distinct app (`Tinycast Beta.app` / `Tinycast.app`)
  with its own bundle id, alongside the local `Tinycast Dev.app`. A new beta dispatch adds
  `-beta.N` using the Actions run number. A retry keeps that number. Stable ships the version as-is.
- **version**: base semver, e.g. `0.2.0`.

Its first step is `Scripts/check-migrations.sh`: a migration that a stable release already shipped
stops the run until it is deleted ([migrations.md](migrations.md)). The check reads tags and history,
so the checkout fetches every commit without blobs.

It requests GitHub's `xcode-27` runner first and selects a released Xcode 27. The workflow checks
for an existing tag or release before signing. It publishes the DMG and zip under `v<full-version>`.
Beta is marked as a prerelease. On success it also bumps the matching cask in the tap and announces
the release on Discord. A stable run also dispatches the Website workflow, because the site reads the
latest version and the [changelog](https://tinycast.dev/changelog/) from GitHub at build time.

The workflow rejects any branch other than `main`, and passes its exact build SHA when creating the
tag. Fork work therefore has to merge into `main` before release; a successful side-branch build can
never publish an incomplete successor release.

The workflow verifies that the app, `ClipboardTextHelper`, `FileIndexHelper` and `Tinycast Dictation`
each contain only arm64 code and target macOS 26.0. The app’s `LSMinimumSystemVersion` must
also be `26.0`. The fork publishes no universal or Intel build.

After `verify-signature.sh`, `Scripts/check-update-path.sh` fails the run unless the last release on
the channel would install this build. The fork ships self-signed with no `.zip.sig` and no
`TinycastUpdatePublicKey`, so that check and the updater both rely on the running copy's designated
requirement. Upstream's Developer ID scripts (`package-release.sh`, `sign-update.swift`,
`import-signing-identity.sh`) stay in `Scripts/` but no workflow runs them.

The fork does not build with `TinycastCloud.entitlements`: a self-signed build gets no CloudKit
container, so the workflow installs no provisioning profile, skips the CloudKit schema check and
`verify-signature.sh` skips its iCloud checks, and iCloud Sync stays unavailable.

Channel builds set `TINYCAST_PRODUCT_NAME` and `TINYCAST_BUNDLE_IDENTIFIER`. Only the app target uses
the channel name. A global `PRODUCT_NAME` override makes both Swift packages emit the same object file.
The Dictation helper derives its own identifier with a `.dictation` suffix. Signature verification
checks that its bundle and signing identifiers agree and remain distinct from the main app.

### Automatic macOS fallback

The [fallback workflow](../.github/workflows/macos-fallback.yml) runs from `main`. Enable it separately
in each repository.

1. Connect the repository to [Groundbox](https://groundbox.dev/docs/ci) and check its macOS capacity.
2. In **Actions → macOS fallback → Run workflow**, select `main`. Run once on `xcode-27` and once
   on `groundbox-macos` at the same commit. Check pickup time, the Xcode 27 build number, release
   tools and unsigned build. These checks have read-only access and skip the release environment.
3. Once the provider is trusted with [release credentials](signing.md#2-the-release-secrets), set
   the **repository variable** `MACOS_FALLBACK` to `groundbox-macos` under **Settings → Secrets and
   variables → Actions → Variables**. Remove it to disable automatic fallback.

GitHub keeps the job until a Mac starts it or GitHub reports that it failed to acquire a runner.
A late pickup runs on GitHub. The fallback never cancels a queued job.

Only a failed first attempt with GitHub's runner acquisition error, no assigned runner and zero
steps qualifies for a single [retry of the same run](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs).
The retry keeps the original commit and build number. A manual cancellation, a failed build or
missing evidence stops recovery. Manual retries use GitHub.

### Release notes

`Scripts/release-notes.sh` composes the release body, and CI runs it just before `gh release create`.
It is safe to run by hand against any tag; it only reads:

```sh
CHANNEL=beta TAG=v0.9.13-beta.61 ./Scripts/release-notes.sh /tmp/body.md /tmp/discord.md
```

The changelog itself comes from GitHub's own release-notes API, which lists every merged PR with its
author and number, so contributors are credited without anyone maintaining a `CHANGELOG.md`, and
without Conventional Commits. **Nothing is ever committed to this repo**: the tag is created
server-side by `gh release create`, and no release, bot or version-bump commit exists.

Two details the script exists for:

- **The previous tag is picked per channel.** Beta and stable tags interleave on `main` (the same
  commit can carry both), so "the previous release" is only ever right within one channel. A stable
  release therefore spans every beta since the last stable.
- **The body is split by `<!-- tinycast:install -->`.** Everything above it is the changelog;
  everything below is the install text, which only a download page needs. The website's changelog
  cuts at that marker in `website/src/lib/changelog.ts`. Full PR URLs are shortened to `#304`, which
  still autolinks on the web.

The Discord announcement carries the same changelog, truncated to fit Discord's component limit, and
pings `@everyone`.

### Homebrew tap automation

The job rewrites the `version` + `sha256` of its cask (`tinycast` or `tinycast@beta`) in the
[`homebrew-tinycast`](https://github.com/abue-ammar/homebrew-tinycast) tap and pushes. It needs a
`HOMEBREW_TAP_TOKEN` repo secret: a fine-grained PAT with **Contents: read/write** on the tap repo.
Without the secret the step logs a warning and skips; the release still publishes. The `sed` is
anchored to `^  version` / `^  sha256`, so a cask's two-space indent on those lines is load-bearing.
