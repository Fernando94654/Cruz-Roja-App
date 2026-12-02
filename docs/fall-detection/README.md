# Apple Watch fall alerts

When Apple Watch detects a hard fall and the person confirms it or doesn't answer, Enlace Vital sends it to the paired iPhone. If **Permitir avisos desde mi reloj** is on, the iPhone sends it to FastAPI, which saves one alert per family member and sends them a push. Up to 20 alerts from the past seven days appear at the top of **Familia**.

## How it fits together

- **Watch** (`CruzRojaWatch` target): `FallDetector` gets the fall from Core Motion and sends it to the iPhone through WatchConnectivity. It always sends; the iPhone decides.
- **iPhone**: `FallRelay` (built by `AppContainer`) keeps the on/off switch and a queue of falls not sent yet, and registers the push token while someone is signed in. `FamilyViewModel` loads the alerts and `FallSettingsViewModel` backs the settings screen.
- **Backend**: `POST /family/fall-alerts` takes falls from the last 15 minutes and ignores repeats. `GET /family/fall-alerts` lists them. `PUT /family/fall-push-device` links a push token to the signed-in account.

## Try it without the entitlement

The Watch app shows **Simular caída**. It sends a fake confirmed fall through the same path as a real one:

1. Run the **CruzRoja** scheme on your iPhone from Xcode. The Watch app installs with it.
2. On the iPhone, sign in with an account that has family in its circle, then turn on **Familia → Detección de caídas → Permitir avisos desde mi reloj**.
3. On the Watch, open Enlace Vital and tap **Simular caída**. The settings screen on the iPhone shows whether the alert was sent.
4. A family member opens **Familia** on their phone (a simulator works) and sees the alert.

## What needs a paid Apple Developer account

A free Personal Team can install both apps on your own iPhone and Watch, but two things need the paid program:

- **Real fall detection**: the account holder requests [Apple’s Fall Detection entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.health.fall-detection) for `mx.tec.losastros.CruzRoja.watchkitapp`. Once Apple approves it, set the **CruzRojaWatch** target’s **Code Signing Entitlements** to `CruzRoja.xcodeproj/FallDetection.entitlements` and add `FALL_DETECTION` to its **Active Compilation Conditions**. Without it the Watch app says fall detection isn't available.
- **Push notifications**: add the **Push Notifications** capability to the **CruzRoja** target. On the backend set `APNS_TEAM_ID`, `APNS_KEY_ID` and `APNS_PRIVATE_KEY` (real newlines or escaped `\n`), plus `APNS_SANDBOX=1` for development builds. `APNS_BUNDLE_ID` defaults to `mx.tec.losastros.CruzRoja`. Without push, family members still see the alert when they open **Familia**.

## Backend

Run the backend with Alembic migration `0013` applied, and point `APIConfig.baseURL` at it.
