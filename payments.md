# Payments Integration Draft (Mobile - Google Play)

Last updated: March 17, 2026

## Goal

Integrate Google Play subscription payments for the Android mobile app.

Phase 1 target:
- One premium subscription plan
- Price: **GBP 5.00 / month**
- Auto-renewing billing

## Subscription Plan Definition

- Product type: `Subscription`
- Product ID: `seerahpod_premium_monthly`
- Base plan ID: `monthly_500_gbp`
- Billing period: `P1M` (monthly)
- Price: `£5.00`
- Region: United Kingdom enabled (expand later as needed)

## Google Play Console Setup

1. Open Play Console for app package `com.seerahpod.app`.
2. Ensure merchant profile is active.
3. Create subscription product:
   - Product ID: `seerahpod_premium_monthly`
   - Name: `SeerahPod Premium Monthly`
4. Create base plan:
   - Base plan ID: `monthly_500_gbp`
   - Auto-renewing
   - Price: `GBP 5.00`
5. Add license testers under Play Console settings.
6. Publish to Internal Testing track (required before real purchase flow works reliably).

## Flutter App Integration Plan

Recommended package:
- `in_app_purchase`

Core flow:
1. Query products from Play using `seerahpod_premium_monthly`.
2. Show paywall UI with `£5/month` plan.
3. Start purchase with Play Billing.
4. Listen to purchase updates stream.
5. Send purchase token + product info to backend for verification.
6. Unlock premium only after backend verification success.
7. Support restore purchases on app start/account screen.

## Backend Contract (Required for Production)

Do not trust client-only purchase state.

Minimum endpoints to add:
- `POST /api/v1/billing/google/verify/`
  - input: `purchaseToken`, `productId`, `basePlanId`, `packageName`
  - action: verify with Google Play Developer API
  - output: normalized subscription status
- `GET /api/v1/auth/subscription/status/`
  - returns current user premium status for app gating

## Data to Persist

Store these fields server-side:
- `user_id`
- `provider` = `google_play`
- `product_id`
- `base_plan_id`
- `purchase_token`
- `status` (`active`, `expired`, `canceled`, etc.)
- `started_at`
- `ends_at`
- `auto_renew`
- `raw_provider_payload` (audit/debug)

## Testing Checklist

1. Internal test build installed from Play track.
2. License tester account used on device.
3. Product query returns `seerahpod_premium_monthly`.
4. Purchase succeeds and transaction callback received.
5. Backend verification marks subscription active.
6. Premium features unlock immediately after verify.
7. Restore purchase works after reinstall/login.
8. Expired/canceled state is reflected in app after refresh.

## Notes

- Keep price fixed at **£5.00 monthly** for now.
- iOS/App Store billing can be added as Phase 2 using the same backend subscription model.
