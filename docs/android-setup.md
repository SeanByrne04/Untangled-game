# Android setup (ads, consent, Remove Ads)

The code for AdMob, UMP consent and Google Play Billing is written and guarded with
`Engine.has_singleton`, so the game runs without any plugin (fake ads in debug, no ads and no
purchase in release). These are the manual steps to make it real. Nothing here is automated.

## 1. Plugins (Godot Asset Library or the plugins' GitHub releases)
Install into `new-game-project/addons/`, then enable them in Project > Project Settings > Plugins.
1. An **AdMob plugin for Godot 4.x** that includes **UMP** (User Messaging Platform).
2. **Godot Google Play Billing** (official `godot-google-play-billing` plugin).

The scripts assume these singleton names and methods. After installing, compare with the
plugin's README and adjust only the constants/call names at the top of:
- `scripts/ads/admob_provider.gd` (`SINGLETON`, `load_banner`, `show_interstitial`, signals)
- `scripts/ads/consent.gd` (`SINGLETON`, UMP method names)
- `scripts/autoload/store.gd` (`BILLING_SINGLETON`, signal and method names, `PRODUCT_ID`)

## 2. Android build template
Project > Install Android Build Template (needs Android SDK/JDK set in Editor Settings > Export > Android).
Then in the Android export preset enable **Use Gradle Build** and tick the plugins you installed.
Do not put keystore details in the repo (see ROADMAP 8.2).

## 3. AdMob
1. Create an AdMob account and an Android app entry for the real package name (set in 8.6).
2. Create banner, interstitial and rewarded ad units.
3. Put the **AdMob app ID** in the plugin's settings (the plugin documents where).
4. Keep `admob_test_units` in `new-game-project/config/ads_config.json` as Google's test IDs
   while testing. Swap in the real unit IDs only in the release build, never commit them.
5. Add your phone as a **test device** (AdMob > Settings > Test devices, or the plugin's debug option).

## 4. UMP consent
In AdMob > Privacy & messaging, create a GDPR message and a US-states message, and publish them.
For testing, set a debug geography / your device's test hash in the plugin so the form shows.
"Privacy options" in Settings becomes active only when the form says it is required.

## 5. Play Console product
1. Create the app in Play Console and upload one internal-testing build (billing needs a signed build uploaded).
2. Monetize > In-app products: create a **managed (one-time) product**, price EUR 1.99,
   with the id `remove_ads` (or change `PRODUCT_ID` in `store.gd` to match).
3. Add your Google account under License testers, and add yourself to the internal testing track.

## 6. Test on a phone (GATE 7)
Test banner, interstitial pacing, rewarded cosmetic ad, the consent form on first launch, Privacy
options re-opening it, buying Remove Ads with a license tester account, then uninstall,
reinstall and tap Restore purchase.
