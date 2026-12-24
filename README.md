# Ribat Raze

Android app for the **Ribat Raze** prototype, an HTML5 Canvas + Matter.js physics game
(aim the cannon, knock down the mudbrick ribat and clear the figures).

The game is bundled inside the APK with [Capacitor](https://capacitorjs.com/) 8.6.3, and
Matter.js 0.19.0 is bundled locally as `www/matter.min.js`, so the app runs completely
offline (no CDN access needed).

## Layout

- `www/index.html` – the game (loads `./matter.min.js`)
- `www/matter.min.js` – Matter.js 0.19.0 (MIT)
- `icon.jpg` – original app icon artwork
- `capacitor.config.json` – appId `com.hotchkie.ribatraze`, appName `Ribat Raze`
- `android/` – Capacitor Android project (versionName 1.0.0, versionCode 1)

## Build

Requirements: JDK 21, Android SDK (compile SDK 36), Node.js.

```bash
npm install
npx cap sync android
cd android
RIBATRAZE_KS_PASS=... RIBATRAZE_KEY_PASS=... ./gradlew assembleRelease
```

The release signing config reads the keystore path from `RIBATRAZE_KEYSTORE`
(default `/workspace/passlog/bubblewrap/keys/signing.keystore`) and the passwords from
`RIBATRAZE_KS_PASS` / `RIBATRAZE_KEY_PASS`. The keystore and passwords are not stored in this repo.

Output: `android/app/build/outputs/apk/release/app-release.apk`
