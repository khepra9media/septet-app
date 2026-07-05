# Septet — Google Play (TWA + Play Billing) Setup

This folder holds the Trusted Web Activity (TWA) config that wraps the existing
PWA (`../index.html`) for Google Play distribution. The web app already
detects this wrapper and switches from Stripe to Google Play Billing —
see `isTWA()` / `purchaseViaPlayBilling()` in `index.html`.

## What's done in code
- `isTWA()` detects the Android wrapper via `document.referrer` (`android-app://...`).
- `getPricingInfo()` returns `method:'play'` in that context, `$6.99/yr` (matches iOS).
- `triggerUnlock()` uses the Digital Goods API + Payment Request API to buy
  `PLAY_SKU = 'septet_annual_access'` and acknowledges the purchase client-side
  (`service.acknowledge(token, 'repeatable')`) — required within 3 days or
  Google auto-refunds the subscription.
- `restorePurchase()` also checks `service.listPurchases()` when running as a TWA.
- The legal disclosure text in the subscription gate switches between
  "Stripe" and "Google Play" depending on `p.method`.
- Stripe is untouched for iOS and regular web visitors.

## What you still need to do (cannot be automated from here)

### 1. Create the subscription product in Play Console
- Play Console → your app → Monetize → Products → Subscriptions
- Product ID: **`septet_annual_access`** (must match `PLAY_SKU` in index.html exactly)
- Price: **$6.99 / year**
- Base plan: auto-renewing, 1 year

### 2. Build the Android App Bundle (.aab)
Two options — pick whichever is easier for you:

**Option A — PWABuilder (no local Android SDK needed):**
1. Go to https://www.pwabuilder.com
2. Enter `https://khepra9media.com/septet/`
3. Generate the Android package — it reads `manifest.json` automatically
4. Under "Signing key" choose to let Google Play manage signing (Play App Signing) — recommended
5. Download the generated project / signed `.aab`

**Option B — Bubblewrap CLI (needs Android SDK + JDK locally):**
```bash
npm i -g @bubblewrap/cli
cd android
bubblewrap init --manifest=./twa-manifest.json
bubblewrap build
```
Bubblewrap will prompt to download the Android SDK/JDK on first run if missing.

### 3. Get the SHA-256 signing fingerprint and finish `assetlinks.json`
- After the first upload to Play Console, go to **Release → Setup → App integrity**
  (App Signing) and copy the **SHA-256 certificate fingerprint**.
- Paste it into `.well-known/assetlinks.json` (replacing the placeholder in this folder).
- **Critical:** that file must be served from your actual site root —
  `https://khepra9media.com/.well-known/assetlinks.json` — NOT under `/septet/`.
  Copy it to wherever `khepra9media.com`'s root is deployed; this repo only
  holds it as the source of truth.
- Verify it resolves correctly before submitting: Google's checker —
  https://developers.google.com/digital-asset-links/tools/generator

### 4. Play Console app listing
- Package name: `com.khepra9media.septet`
- Category: Lifestyle or Education
- Privacy policy URL (required — same one used for the iOS/Stripe submission)
- Data safety form, content rating questionnaire, screenshots (reuse the
  App Store screenshots — same phone-shaped PWA UI works for both)

### 5. Test before releasing
- Play Console supports **license testers** and **internal testing tracks** —
  add your own Google account as a tester so you can complete a real (or
  Play's test-mode) purchase against `septet_annual_access` before going live.
- Confirm: purchase → acknowledgment → `isUnlocked()` becomes true → premium
  features unlock, exactly like the Stripe flow does today.
- Confirm "Restore Previous Purchase" finds the subscription via
  `listPurchases()` after reinstalling.

## Known limitation (matches existing Stripe flow)
There is no server-side purchase-receipt verification — the client
acknowledges and unlocks directly, the same trust model the existing Stripe
`#stripe_success` redirect already uses. This is acceptable for launch but if
this app scales, consider a small verification endpoint using the Play
Developer API (`purchases.subscriptions.get`) before granting entitlement.
