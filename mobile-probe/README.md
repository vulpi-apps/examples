# mobile-probe (Android, iOS, and Desktop)

Cross-platform `vulpi.runtime.WebviewBackend` bridge verification app targeting
Android, iOS Simulator, iOS device, and desktop hosts.

It serves `vulpi://app/index.html` with inline JavaScript that invokes:

- `window.__vulpi__.invoke('os.info', {})` — granted for `vulpi://app`
- `window.__vulpi__.invoke('fs.read', { path: '/etc/passwd' })` — denied by the
  default deny-by-default `capabilities.PermissionSet`
- `window.__vulpi__.invoke('probe.done', ...)` — validates the bridge report and
  prints `MOBILE_PROBE_BRIDGE_OK`

## Quickstart (`npm` / `npx` + Vulpi `v0.17.0+`)

Stage `mobile-probe` into a standalone project directory with a `v.mod` manifest
(or run from a scaffolded project):

```bash
proj="$(mktemp -d)"
cp -R mobile-probe/* "$proj/"
cat > "$proj/v.mod" <<'EOF'
Module {
	name: 'mobile_probe'
	version: '0.17.0'
	description: 'Vulpi mobile WebviewBackend bridge probe'
	dependencies: ['https://github.com/vulpi-apps/vulpi']
}
EOF

# Check mobile SDK/NDK/Xcode readiness
npx @vulpi-apps/cli doctor --target android
npx @vulpi-apps/cli doctor --target ios-sim

# Build Android debug APK (requires Android SDK/NDK + JDK 17)
npx @vulpi-apps/cli build --target android "$proj"

# Build iOS Simulator .app / unsigned device .ipa (macOS with Xcode)
npx @vulpi-apps/cli build --target ios-sim "$proj"
npx @vulpi-apps/cli build --target ios "$proj"

# Launch LAN dev server with terminal QR code for phone / simulator install
npx @vulpi-apps/cli dev --target android "$proj"
npx @vulpi-apps/cli dev --target ios-sim "$proj"
```

## V-native tests and mobile C-codegen

```bash
# Headless MockBackend tests & formatting
v -no-parallel fmt -verify mobile-probe/
v -no-parallel test mobile-probe/

# Mobile C-codegen smoke (works without Android SDK/NDK or Xcode)
v -no-parallel -os android -o /tmp/mobile_probe_android.c mobile-probe/
v -no-parallel -os ios -o /tmp/mobile_probe_ios.c mobile-probe/
```
