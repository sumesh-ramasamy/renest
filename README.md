# Renest

AI room redesign that keeps your actual room. A Flutter app for iOS and
Android: take a photo, pick a style, and get a redesign that keeps the same
walls, windows and layout.

> **Status: unreleased prototype.** Built in July 2026 and never released on
> the App Store or Google Play. Published as a reference implementation; it is
> not actively maintained.

<p>
  <img src="docs/screenshots/renest-1.png" width="230" alt="Renest screenshot 1">
  <img src="docs/screenshots/renest-2.png" width="230" alt="Renest screenshot 2">
  <img src="docs/screenshots/renest-3.png" width="230" alt="Renest screenshot 3">
</p>

## What it does

- **Redesigns the room you photographed.** The generation prompt and the
  model choice are tuned to preserve the real room, not invent a new one.
- **Credits, not subscriptions.** Credit packs, a free retry, and automatic
  refunds when a generation fails.
- **Your data is yours.** Save to Photos, a cloud gallery, and a
  delete-my-data action that removes everything server-side.
- **Content reports.** Users can report a generated image.

## How it is built

- **App:** Flutter for iOS and Android.
- **Backend:** Firebase auth, Firestore, Storage and Cloud Functions.
  `functions/index.js` has `generateDesign` (credit accounting, free retry,
  refunds), `deleteDesign`, `deleteMyData` and a RevenueCat webhook. The model
  API key and the webhook token are Cloud Functions secrets and never ship in
  the app.
- **Rules:** `firestore.rules` and `storage.rules` make credits and generated
  designs server-written only, so a client can never mint credits. Uploads are
  owner-only, images only, and capped at 10 MB.
- **Purchases:** RevenueCat credit packs. Put your public SDK keys in
  `lib/src/config.dart`; until then the paywall shows the packs with inert
  buttons.
- **Demo mode:** if Firebase fails to initialise, the app falls back to a mock
  generator with three demo credits.

## Run it

This repository ships no Firebase configuration, so you need your own project.

```sh
flutter pub get
flutterfire configure        # writes lib/firebase_options.dart and the native config files
cd functions && npm install && cd ..
firebase functions:secrets:set GEMINI_API_KEY
firebase deploy --only functions,firestore:rules,storage
flutter run
```

For iOS, set your own development team and bundle identifier in Xcode.

## Model bake-off tool

`tools/bakeoff/bakeoff.mjs` runs the same room photos through candidate image
models and writes a side-by-side HTML page, which is how the model was chosen.

```sh
cd tools/bakeoff
export GEMINI_API_KEY=...
export FAL_KEY=...
mkdir photos                 # add your own room photos
node bakeoff.mjs ./photos
open out/index.html
```

## Assets

The demo and style images in `assets/` were generated for this project. No
third-party imagery is included.

## Licence

MIT. See [LICENSE](LICENSE).
