# AI Application Playground (Reference App B)

Demonstrates hosting untrusted AI-generated HTML/JS apps in isolated
sandboxes powered by Vulpi's custom protocol, content rules, and OS
confinement APIs:

- **Custom URI scheme + fail-closed `SchemeGate`:** Serves each app from
  `sandboxapp://localhost/<app_id>/index.html`, returning `503` while
  security rules initialize and `200` with strict `connect-src 'none'`
  CSP once `mark_scheme_ready` opens the gate.
- **Isolated per-app roots:** Uses `plugins.fs.MultiRootFs` (`app`,
  `cache`, `resource` roots per `app_id`) and rejects cross-app
  traversal or foreign hosts.
- **Native network & IPC isolation:** Installs
  `default_child_frame_block_rules_json()`, disables WebRTC and link
  preconnect, blocks external/script navigations and popups, and seals
  host IPC exclusively to `vulpi://app`.
- **OS confinement:** Probes `plugins.confinement.capabilities()`,
  generates Seatbelt profiles, and surfaces fail-closed policy errors.

## Quickstart (`npm` / `npx`)

```bash
# Check environment & manifest (works out of the box without V installed):
npx @vulpi-apps/cli doctor
npx @vulpi-apps/cli check

# Launch or build natively (requires V 0.5.3+ & OS WebView headers):
npx @vulpi-apps/cli dev
npx @vulpi-apps/cli build --profile release
```

> Tip: Install locally with `npm install --save-dev @vulpi-apps/cli` to run
> `npx vulpi ...` (or use Homebrew / AUR).

## Run and test (V CLI)

```bash
v test ai-app-playground/
v run ai-app-playground/
xvfb-run -a v run ai-app-playground/ -- --smoke
```
