# Loop Control (Per-Song)

This document describes the **player repeat/loop button** behavior.

## Goal

- Loop should apply to the **current song only**.
- It should **not** modify or conflict with playback settings (speed, autoplay-next, etc.).

## Where it is implemented

- UI toggle:
  - `app_designs/lib/features/player/presentation/player_screen.dart`
- Audio handling logic:
  - `app_designs/lib/core/audio/seerah_audio_handler.dart`

## Behavior

1. User taps the repeat icon in the player (right side of speed control).
2. Player calls `handler.setRepeatMode(...)`:
   - OFF -> `AudioServiceRepeatMode.one`
   - ON -> `AudioServiceRepeatMode.none`
3. Handler stores repeat state as a **track-scoped key** (`_repeatSingleTrackKey`).
4. Handler applies just_audio loop mode:
   - ON -> `LoopMode.one`
   - OFF -> `LoopMode.off`
5. Player icon reflects live state from `PlaybackState.repeatMode`:
   - ON -> green repeat icon
   - OFF -> default inactive repeat icon

## Per-song scope (important)

- Repeat is bound to the active track key (`trackId`, fallback: media item id).
- When track changes, handler checks active track key:
  - if it differs from `_repeatSingleTrackKey`, repeat is cleared automatically.
- This guarantees repeat does not carry over to other songs.

## Interaction with autoplay-next

- On natural completion, `_maybeAutoPlayNextOnCompletion()` now exits early if single-track repeat is enabled.
- Result: while repeat is ON, the current track loops and queue does not advance.

## Interaction with playback settings

- No backend patch is sent for repeat.
- No data is written to user settings.
- Existing settings (`playbackSpeed`, `autoPlayNext`, etc.) remain independent.

## Reset behavior

- On player dismiss action, handler clears repeat state and sets loop mode OFF.

## Manual test checklist

1. Open Player and start any track.
2. Tap repeat icon once:
   - icon turns active/green.
3. Let the track reach the end:
   - same track starts again.
4. Tap repeat icon again:
   - icon returns inactive.
5. Skip to next track while repeat ON:
   - repeat should reset (new track not forced to loop).
6. Change speed while repeat ON:
   - speed still works; repeat still loops only current track.
7. Reopen player on another track:
   - repeat should not be automatically ON for the new track.
