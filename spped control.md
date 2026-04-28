# Speed Control (Music Player)

This app uses **Flutter + Riverpod + audio_service + just_audio** for playback speed control.

## What kind of code is used

- **UI layer (Flutter widgets)**
  - Player speed chip in `lib/features/player/presentation/player_screen.dart`
  - Playback settings screen in `lib/features/profile/presentation/playback_settings_screen.dart`
- **State layer (Riverpod StateNotifier)**
  - `PlaybackSettingsController` in `lib/features/profile/presentation/playback_settings_providers.dart`
- **Audio engine layer**
  - `SeerahAudioHandler` in `lib/core/audio/seerah_audio_handler.dart`
  - Actual speed application via `just_audio`:
    - `_player.setSpeed(...)`
    - `_player.setPitch(1.0)` (pitch lock while changing speed)
- **Backend persistence**
  - Mobile API calls in `lib/features/auth/data/auth_api.dart` (`/api/v1/auth/settings/`)
  - Django `UserSettings.playback_speed` in `backend/api/models.py`

## Speed values supported

The app uses a fixed cycle/options list:

- `0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0`

Range is enforced everywhere using clamp:

- `0.25x` minimum
- `2.0x` maximum

## How it works (tap in player)

1. In player screen, tapping speed chip calls `_toggleSpeed()`.
2. `_toggleSpeed()` picks the next value from `_speedCycle`.
3. It calls:
   - `playbackSettingsControllerProvider.notifier.updatePlaybackSpeed(next)`
4. `updatePlaybackSpeed()` sends patch `{'playback_speed': speed}` through `_updatePatch(...)`.
5. `_updatePatch(...)` does optimistic local update first, then calls `_applyToAudioHandler(...)`.
6. `_applyToAudioHandler(...)` sends `customAction('applyPlaybackSettings', {...})` to `SeerahAudioHandler`.
7. In handler, `_applyPlaybackSettings(...)` parses `playbackSpeed`, clamps it, and runs:
   - `await _player.setSpeed(_playbackSpeed);`
   - `await _player.setPitch(1.0);`
8. Playback state stream emits current speed (`PlaybackState.speed`), and UI label updates from:
   - `snapshot.data?.speed ?? settings.playbackSpeed`

## How it persists

After local apply, `_updatePatch(...)` also calls backend:

- `PATCH /api/v1/auth/settings/` with `playback_speed`

Django validates `playback_speed` in `UserSettingsUpdateSerializer` (0.25 to 2.0), saves to `UserSettings`, and returns updated settings.

On app auth/session sync (`main.dart` listener), app calls:

- `syncFromBackend(accessToken: token)`

Then fetched speed is applied to audio handler again, so speed remains consistent across app restarts/login sessions.

## Related behavior

- When a new track is loaded (`_setActiveTrack`), handler applies current `_playbackSpeed` again:
  - `await _player.setSpeed(_playbackSpeed);`
  - `await _player.setPitch(1.0);`
- So speed is not reset per track; it remains global per user settings.
