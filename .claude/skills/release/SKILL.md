---
name: release
description: Build a viOS release APK — app-wide impeccable audit, version bump, flutter build apk. Only when the owner asks for a release.
disable-model-invocation: true
argument-hint: "[version, e.g. 1.1.0]"
---

# viOS release

The owner starts this with `/release`. The main session hands the build to the `release-docs` agent and reports back.

1. **Clean tree.** `git status` must be clean and on `main` (or the branch the owner named). If not, stop and report.
2. **Checks.** `flutter analyze` (clean) and `flutter test` (pass). Stop on failure.
3. **Audit.** Run `impeccable` in audit mode across every shipped screen (AGENTS.md requires it before a release). Report the findings, most severe first. Don't fix them; the owner decides whether they block.
4. **Version.** In `pubspec.yaml`, `version: X.Y.Z+N`. Set `X.Y.Z` to the argument (or bump the minor version if none was given) and always increase the build number `N` by 1, because Android refuses to install over a higher build number.
5. **Build.**
   ```bash
   flutter build apk --release --dart-define-from-file=env/dev.json
   ```
   Output: `build/app/outputs/flutter-apk/app-release.apk`. Local builds sign with `android/key.properties` when present (else the debug key).
6. **Report.** Version, APK path and size, audit findings. The main session asks the owner before committing the version bump.

CI: each push to main, except pushes that only touch `.md` files, `docs/`, `.claude/` or `dev/`, runs `.github/workflows/release-apk.yml`, which builds a signed APK (build number `100 + run number`) and publishes it as a GitHub Release that Obtainium installs over Wi-Fi, so the `pubspec.yaml` build number matters only for local builds. A local build (e.g. `scripts/install-release.ps1`) has a lower build number than the CI build on the phone, so Android refuses it as a downgrade: pass `--build-number` above the latest release, or uninstall first. One-time setup: `scripts/setup-release-signing.ps1` creates the keystore and GitHub secrets (back up `android/app/upload-keystore.jks` and `android/key.properties`).

Never print `env/dev.json`, never commit the APK, never push or tag without the owner's go-ahead.
