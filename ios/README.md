# Septet for iOS

An Xcode wrapper (from PWABuilder, see `LICENSE`) that loads
`https://khepra9media.com/septet/app/store`. It does **not** load `index.html`
from this repository.

Open `Septet.xcodeproj`. There are no CocoaPods.

## Before you submit

1. **Signing:** target Septet > Signing & Capabilities > choose your Team.
2. **Subscription:** in App Store Connect, create an auto-renewing subscription.
   Product ID `septet_annual_access`, duration 1 year, price $6.99.
   Attach the subscription to the first app version you submit.
3. **Paid Apps agreement:** sign it in App Store Connect > Business, and add
   banking and tax details. Purchases do not load without this.
4. **Privacy policy:** confirm `https://khepra9media.com/privacy-policy/` loads,
   or change `privacyURL` in `Septet/Store.swift`.
5. **Test on an iPhone** with a Sandbox Apple Account: subscribe, restore,
   close and reopen the app, and check that premium screens unlock.

## How payment works in the app

- The web page's Subscribe and Restore buttons open Apple's purchase flow.
- Links to `buy.stripe.com` open the Apple paywall instead.
- The app sets `septet_unlocked_v1` from Apple's records. Gift codes are hidden.
- This assumes the `/store` page uses the same names as `index.html`
  (`triggerUnlock`, `restorePurchase`, `septet_unlocked_v1`). Verify on a device.

## Not included

Push notifications and Firebase were removed. Mac Catalyst is turned off.
