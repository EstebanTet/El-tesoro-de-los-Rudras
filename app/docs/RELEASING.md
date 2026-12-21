# Releasing

Pushing a tag `vX.Y.Z` tests, builds and signs a release by itself and leaves it as a draft (`.github/workflows/release.yml`). The release holds the universal APK, the arm64 APK for app stores and `SHA256SUMS`. Its text is written by the workflow: the pull requests since the last tag, grouped by label (`.github/release.yml`), the install notes, the SHA-256 of each APK, the signing certificate and the command that checks where a file was built.

How the work is split:

1. **version**: checks the tag against `pubspec.yaml`. **librashader** (one job per ABI) and **apk** (universal and store) then build in parallel, while **test** runs the analyzer and the Dart and Kotlin tests. None of them has signing keys.
2. **sign**: the only job that sees the keys. It downloads the APKs, signs them with the original key and the release key joined by the rotation proof, checks that the result carries the release certificate and deletes the keys. It runs no code from the repository.
3. **publish**: the only job that can write. It attests where the files were built and creates the draft.

The sign job uses the `release` environment, so it waits for the owner's approval: no release is signed without it.

## Before starting

- The files of the signing keys: the original keystore, the release keystore and the rotation proof (`dsnes-lineage.bin`), as used by `tool/sign_release.sh`, and their passwords. Keep a copy outside the computer: without them no update can be published.
- `gh` logged in as an administrator of the repository.

## Set up (once)

1. Create the `release` environment, with the owner as required reviewer, open only to tags `v*`. `OWNER_ID` comes from `gh api users/OWNER --jq .id`:

   ```sh
   gh api -X PUT repos/OWNER/DSnes/environments/release --input - <<'JSON'
   {"reviewers": [{"type": "User", "id": OWNER_ID}],
    "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
   JSON
   gh api -X POST repos/OWNER/DSnes/environments/release/deployment-branch-policies -f name='v*' -f type=tag
   ```

2. Store the keys in that environment (always with `--env release`; a secret stored for the whole repository is not seen by these jobs). Each command asks for the password on the terminal:

   ```sh
   base64 < ~/.android-keys/dsnes-old-debug.keystore | gh secret set DSNES_OLD_KEYSTORE_BASE64 --env release -R OWNER/DSnes
   gh secret set DSNES_OLD_KEYSTORE_PASSWORD --env release -R OWNER/DSnes
   base64 < ~/.android-keys/dsnes-release.jks | gh secret set DSNES_RELEASE_KEYSTORE_BASE64 --env release -R OWNER/DSnes
   gh secret set DSNES_RELEASE_KEYSTORE_PASSWORD --env release -R OWNER/DSnes
   base64 < ~/.android-keys/dsnes-lineage.bin | gh secret set DSNES_LINEAGE_BASE64 --env release -R OWNER/DSnes
   ```

3. Turn on **Immutable releases** (Settings → General). Once a release is published, its files can no longer be replaced, added or deleted, and its tag name can never be used again, even if the release is deleted; the text can still be edited. This is what keeps the published APKs as the workflow built them.
4. Recommended: add a ruleset so that only administrators can create, move or delete tags `v*`. Without it, anyone with write access can start a build (a release is still only signed after the owner approves).

## Each release

1. Raise `version:` in `pubspec.yaml` and merge it. The tag must match it (`0.11.4+28` is tag `v0.11.4`); the workflow stops otherwise.
2. Push the tag:

   ```sh
   git tag v0.11.4 && git push origin v0.11.4
   ```

3. Open the **Actions** tab, then the run named *Release*, and approve the pending deployment (sign).
4. When the run is green, open **Releases**: the new version is there as a draft that only the maintainers can see.
5. Download its `DSnes-vX.Y.Z.apk`, install it over the current version and try it.
6. Edit the notes (what is new, the link to the Ko-fi post) and publish the draft. The app offers the update from that moment.

The run stops before the draft if a test fails or if an APK is not signed with the release certificate.

The workflow never replaces files of an existing release. With immutable releases on, a published version cannot be redone: fix the problem and release the next version.

## Checking a download

```sh
gh attestation verify DSnes-vX.Y.Z.apk -R OWNER/DSnes \
  --signer-workflow OWNER/DSnes/.github/workflows/release.yml \
  --source-ref refs/tags/vX.Y.Z --deny-self-hosted-runners
sha256sum -c SHA256SUMS
```

The attestation shows where the file was built, not that the code is safe.
