# Notification Debug Summary

This file documents the issues that blocked playback and popup notifications, and the fixes applied.

## Problems Encountered
- Local popup notifications failed with `invalid_icon` because the icon resource was missing or referenced incorrectly.
- Playback notifications crashed with `ArrayIndexOutOfBoundsException` because `androidNotificationIcon` was set without the required `type/name` format.
- Android caches native resources, so hot reload did not apply icon changes.
- Using a full-color logo as the small notification icon renders as a white blob because Android forces monochrome small icons.

## Fixes Applied (Local Popup Notifications)
- Added a valid drawable small icon and referenced it by name without extension.
- Re-initialized `NotificationsService` on app start and added permission checks.
- Added debug logs around notification permission and show calls for visibility.

## Fixes Applied (Playback Notifications)
- Set the small icon format correctly:
  - `androidNotificationIcon: 'drawable/ic_notification'` (required `type/name` format).
- Placed the icon in drawable:
  - `android/app/src/main/res/drawable/ic_notification.png`
- Set album art via MediaItem `artUri` using:
  - `android.resource://com.example.app_designs/drawable/notilogo`
- Uninstall + clean rebuild required to apply native config:
  - `flutter clean`
  - `cd android && .\gradlew.bat clean`
  - `flutter uninstall`
  - `flutter pub get`
  - `flutter run`

## Why the white blob happened
- Android renders small notification icons as monochrome glyphs.
- Full-color logos get flattened to a single color, which becomes a white blob.
- The correct approach is a simplified monochrome glyph for the small icon and the full logo as album art.

## Result (Current)
- Playback notification shows without crashing.
- Local popup notifications trigger on tap.
- Album art displays the SeerahPod logo.
- Small icon requires a simplified monochrome glyph to avoid the white blob.
