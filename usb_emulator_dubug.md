# USB and Emulator Debug Guide

This guide explains how to switch the Flutter app between USB device mode and Android emulator mode.

## Current `.env` keys

- `API_BASE_URL`
- `GOOGLE_SERVER_CLIENT_ID`

Current USB value:

```env
API_BASE_URL=http://127.0.0.1:8000
GOOGLE_SERVER_CLIENT_ID=253317135644-h9ohq3q08qccl7simo5s4j37jirpr4ad.apps.googleusercontent.com
```

## USB device mode

1. Keep `.env` as:
   - `API_BASE_URL=http://127.0.0.1:8000`
2. Run backend:
   - `python manage.py runserver 0.0.0.0:8000`
3. Enable reverse port mapping:
   - `adb reverse tcp:8000 tcp:8000`
4. Run app:
   - `flutter run`

## Emulator mode

1. Change `.env` to:
   - `API_BASE_URL=http://10.0.2.2:8000`
2. Remove old reverse mapping:
   - `adb reverse --remove-all`
3. Run backend:
   - `python manage.py runserver 0.0.0.0:8000`
4. Run app:
   - `flutter run`

## If sign-in fails

1. Verify backend health:
   - `http://127.0.0.1:8000/api/health/` (from host browser)
2. Confirm mode + URL:
   - USB -> `127.0.0.1`
   - Emulator -> `10.0.2.2`
3. Restart app after `.env` changes:
   - `flutter clean`
   - `flutter pub get`
   - `flutter run`
4. If Google error is `ApiException: 10`, verify Google Cloud OAuth:
   - Android package name `com.seerahpod.app`
   - Debug SHA-1 added
   - `GOOGLE_SERVER_CLIENT_ID` matches the same project

## Quick switch checklist

- USB -> set `127.0.0.1` + run `adb reverse tcp:8000 tcp:8000`
- Emulator -> set `10.0.2.2` + run `adb reverse --remove-all`
- Always restart the app after switching mode

## ADB quick commands

```bash
adb devices
adb reverse tcp:8000 tcp:8000
adb reverse --list
adb reverse --remove-all
```
