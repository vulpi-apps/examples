# mobile-showcase (Android, iOS, and Desktop)

Reference mobile showcase for Vulpi `v0.19.0+` demonstrating:

- P0 mobile plugins: `vulpi.plugins.haptics`, `vulpi.plugins.share`, and
  `vulpi.plugins.biometrics`
- P1 mobile plugins & snapshot: `vulpi.plugins.geolocation` (`watch_position`),
  `vulpi.plugins.keyboard`, `vulpi.plugins.camera`, and `webview.capture_snapshot`
  (fail-closed `UnsupportedError` on desktop, deterministic driver hooks in tests)
- Runtime OS permissions (`permissions.check` / `permissions.request`) and
  `window.set_status_bar`
- Safe-area CSS custom properties (`--vulpi-safe-area-top|right|bottom|left`)
- `asset://` HTTP `206 Range` media playback (`chime.wav`) + `GrantRegistry`
- `BinaryStore` (`vulpi://ipc-bin/`) zero-port binary transfers
- Deep-link (`deep-link://new-url`) and Android back-button
  (`mobile:back_pressed`) event listeners

## Quickstart (`npm` / `npx` + Vulpi `v0.18.0+`)

```bash
npx @vulpi-apps/cli doctor --target android
npx @vulpi-apps/cli build --target android mobile-showcase/
npx @vulpi-apps/cli build --target ios-sim mobile-showcase/
```

## Headless MockBackend tests & mobile C-codegen

```bash
v -no-parallel fmt -verify mobile-showcase/
v -no-parallel test mobile-showcase/
v -no-parallel -os android -o /tmp/mobile_showcase_android.c mobile-showcase/
v -no-parallel -os ios -o /tmp/mobile_showcase_ios.c mobile-showcase/
```
