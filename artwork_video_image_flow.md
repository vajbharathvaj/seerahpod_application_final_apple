# Artwork Video/Image Flow

## Purpose
This document describes the complete artwork flow for tracks across backend and app:
- Cover video support for artwork surfaces
- Multiple cover image support with slider behavior
- Single image fallback behavior
- Data keys and payload propagation from API to player UI

## Current Rendering Priority
For track artwork surfaces, rendering order is:
1. `videoUrl` (if present and playable) -> looped, muted video
2. `coverImageUrls` (if available) -> auto slider when more than one
3. `coverImageUrl` (single fallback image)
4. Local/default icon or placeholder

Notes:
- Artwork video is independent from audio play/pause controls.
- Video is looped and muted.
- If video init fails, image flow is used.

## Backend Contract
### Public track responses now include
- `cover_image_url` (string, optional)
- `cover_image_urls` (list of strings)

### Backend changes made
File: `seerahpod/backend/api/views.py`
- Added helper: `_track_cover_image_urls(track)`
- Added `cover_image_urls` to `RecommendationTrackSerializer`
- Added `cover_image_urls` in:
  - recommendations fallback payload
  - home continue-listening payload
  - home recently-played payload
  - playlist tracks payload
- Added prefetches for `cover_images` to avoid N+1 queries

### Source model relationship
- Track model has `cover_image_url` and related `cover_images` table (`TrackCoverImage`)
- `cover_image_urls` is derived from `track.cover_images` plus `cover_image_url`

## App Data Parsing
### Mobile parsers accept all of these artwork shapes
1. `cover_image_urls: ["..."]`
2. `cover_images: [{ image_url: "..." }, ...]`
3. `cover_image_url: "..."`

Files:
- `seerahpod/app_designs/lib/features/home/data/api_home_repository.dart`
- `seerahpod/app_designs/lib/features/search/data/search_api.dart`
- `seerahpod/app_designs/lib/features/library/data/library_api.dart`

Each parser now:
- builds `coverImageUrls` list with de-duplication
- resolves URLs against active base URL
- keeps `coverImageUrl` as first item fallback

## App Models Updated
Added `coverImageUrls` to:
- `ListeningItem`, `RecommendationItem`, `PodcastItem`, `RecentItem`
- `SearchTrack`
- `LibraryTrackItem`, `LibraryPlaylistTrack`
- `PlayerQueueItem`, `PlayerTrackData`

## URL Utility Helpers
File: `seerahpod/app_designs/lib/core/utils/media_url.dart`
- `resolveMediaUrls(Iterable<String?>)`
- `resolveArtworkImageUrls({imageUrls, fallbackImageUrl})`

This ensures:
- all artwork URLs are normalized
- multi-image list is preferred
- single URL fallback still works

## Audio Handler / Player Payload Flow
File: `seerahpod/app_designs/lib/core/audio/seerah_audio_handler.dart`
- `coverImageUrls` accepted in custom action payload
- `coverImageUrls` propagated into `MediaItem.extras`
- queue parsing supports `coverImageUrls`

File: `seerahpod/app_designs/lib/features/player/presentation/player_screen.dart`
- sends `coverImageUrls` in load payload and queue payload
- reads `extras['coverImageUrls']` for player artwork

## Slider Behavior
Slider is enabled only for images when image count > 1.
- Interval: every 3 seconds
- Single image: stays static
- Multi image: rotates index modulo length
- On network error: tries next image candidate

Implemented in these widgets:
- Home artwork image widget
- Search result image widget
- Library track image widgets
- Player artwork image widget
- Playlist/category artwork widgets when in image mode

## Screen Coverage
### Video-first + image slider fallback is active in
- Home screen sections
- Search results
- Search category tracks
- Library songs/podcasts track rows
- Library playlist track rows
- Player artwork card

## Debug Expectations
Useful log prefixes:
- `[PlayerVideo] ...` for video initialization/sync lifecycle
- `[AudioLoad] ...` for media item and payload mapping

When working correctly:
- If video exists and initializes: video keeps looping
- If next track has no video: image artwork appears
- If multiple images exist: image artwork rotates automatically

## Operational Notes
If new backend fields are added in the future, keep parser fallback compatibility:
- prefer list fields
- keep single URL as fallback
- avoid breaking old payloads

## Quick Verification Checklist
1. Upload track with one cover image -> app shows one static image.
2. Upload track with multiple cover images -> app rotates images every ~3s.
3. Upload track with cover video + images -> app shows looping video.
4. Make video fail/unreachable -> app falls back to image slider.
5. Switch to next track without video -> video clears and image artwork displays.
