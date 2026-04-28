# Mobile Hosting Switch

The Flutter app is currently pointed at the hosted backend:

- `https://seerahpodgreen-production.up.railway.app`

## What changed

- `lib/core/config/app_config.dart`
  - Default `apiBaseUrl` now falls back to the Railway URL.
- `.env`
  - `API_BASE_URL` now points to the Railway URL.
  - The old local URL is kept commented out for quick rollback.
- `.env.example`
  - Updated to show the hosted backend by default.
- Local fallback URLs were commented out in:
  - `lib/features/auth/data/auth_api.dart`
  - `lib/features/home/data/api_home_repository.dart`
  - `lib/features/library/data/library_api.dart`
  - `lib/features/search/data/search_api.dart`
  - `lib/core/audio/play_event_api.dart`
  - `lib/core/utils/media_url.dart`

This disables automatic fallback to:

- `http://10.0.2.2:8000`
- `http://127.0.0.1:8000`
- `http://localhost:8000`

## How to revert to local development

1. In `.env`, switch `API_BASE_URL` back to a local backend, for example:
   - `API_BASE_URL=http://127.0.0.1:8000`
2. In `lib/core/config/app_config.dart`, change the default fallback URL back to your local backend if you want a local default when `.env` is missing.
3. Uncomment the local fallback entries in the API and media helper files listed above if you want the app to probe local addresses automatically again.
4. Restart the Flutter app so the new environment value is reloaded.

## Notes

- `AppConfig.apiBaseUrl` is still the single source of truth.
- Relative media paths will now resolve against the hosted backend by default.
