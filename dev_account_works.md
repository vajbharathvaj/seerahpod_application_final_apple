# Developer Account Setup Notes (Android)

Last updated: March 17, 2026

## Scope

This document records the Android release-signing setup and Play Developer account readiness work done for SeerahPod mobile.

## Completed

1. Release signing is configured in Gradle.
2. Upload keystore created locally.
3. `key.properties` wired for release builds.
4. Signed release AAB generated.

## Files Created/Updated

- `app_designs/android/app/build.gradle.kts` (release signing config)
- `app_designs/android/key.properties` (local signing properties)
- `app_designs/android/app/upload-keystore.jks` (upload key)
- `app_designs/build/app/outputs/bundle/release/app-release.aab` (signed bundle)

## Signing Certificate Fingerprints

Alias: `upload`  
Owner: `CN=SeerahPod, OU=Mobile, O=SeerahPod, L=London, ST=London, C=GB`

- SHA1: `D2:2E:05:EF:52:0E:72:D6:9E:4D:EB:3B:C5:28:6A:FB:1D:B8:CB:4B`
- SHA256: `CA:65:0F:7C:E0:79:77:10:4B:55:AE:17:FF:89:86:48:95:0B:72:44:A3:9B:D7:DD:72:B0:67:67:DB:7A:24:56`

Use these fingerprints in Google Cloud/Play integrations where Android signing fingerprints are required.

## Build Command

From `app_designs/`:

```powershell
flutter build appbundle --release
```

Output bundle:

`build/app/outputs/bundle/release/app-release.aab`

## Current Note

- A signed `.aab` was produced successfully.
- Local machine sometimes reports build-time warnings/errors related to debug symbol stripping or file lock during subsequent builds.
- If that happens, close Android Studio/Gradle processes and rebuild.

## Security Notes

1. Do not commit `android/key.properties`.
2. Do not commit/share `android/app/upload-keystore.jks`.
3. Backup both files securely (password manager + encrypted backup).
4. Losing the upload keystore can block future Play updates.

## Related Docs

- `app_designs/payments.md` (Google Play subscription draft, £5/month plan)
