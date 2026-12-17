# KTG TRUTH OR DARE — starter project

A Flutter Android starter with a neon-purple home screen and local demo room UI. The project is intentionally a starter, not a finished online game: room creation/joining, shared turn state, player presence, and voice transport need live service credentials and integration before real multiplayer works.

## Included
- Flutter Android app UI: player name, create/join room screens, room code, Truth/Dare/Skip demo flow.
- Safe, age-appropriate sample prompts.
- Node/Express LiveKit token service. The API secret stays on the server; never put it in the app.

## Requirements
- Flutter SDK and Android toolchain
- A Firebase project (Firestore enabled) for shared room/player/turn state
- A LiveKit Cloud project (or self-hosted LiveKit) for voice

## Setup
1. Install Flutter and run `flutter doctor`.
2. In this folder run `flutter create .` if platform folders are missing.
3. Create a Firebase project, add an Android app using your Android application ID, then place the generated `google-services.json` in `android/app/`. Configure FlutterFire with `flutterfire configure` and initialize Firebase in `lib/main.dart` before adding Firestore integration.
4. In `server/`, run `npm install`, copy `.env.example` to `.env`, and fill in your LiveKit URL, API key, and API secret.
5. Deploy the token server over HTTPS. The app must call `POST /token` with `{ "roomName": "...", "participantName": "..." }`, then connect `livekit_client` using the returned `serverUrl` and `token`.
6. Add Firestore rules and transaction-based room joining that enforces a maximum of 10 members. Do not trust a client-side player count.
7. Run `flutter pub get` and `flutter run` on an Android device.

## Important implementation notes
- Current room screen is a UI prototype. It does not yet create real Firestore rooms or connect LiveKit; the microphone button currently demonstrates the mute control state only.
- Implement room membership with a Firestore transaction and reject joins when 10 active members are already present.
- Keep LiveKit API secrets only in the server environment. Never ship them in the APK.
- Add explicit microphone permission handling, user consent before joining voice, mute/deafen controls, report/block, host removal, and leave-room actions before release.
- Use age-appropriate prompts. Players must be able to skip any prompt without penalty. Do not collect precise location or unnecessary personal information.

## Build APK from a phone using GitHub Actions
1. Create a GitHub repository and upload the contents of this project to its `main` branch.
2. Open the repository's **Actions** tab and select **Build KTG Android APK**.
3. Tap **Run workflow** (or let the first push trigger it).
4. When the workflow succeeds, open the run and download the `ktg-truth-or-dare-android` artifact. Extract it to get `app-release.apk`.

This workflow builds the current UI starter. It does not activate Firebase multiplayer or LiveKit voice chat; those require project credentials and app-side integration first. Never commit API secrets or `.env` files.
