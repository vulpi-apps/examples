# Notes example

Ported from `vulpi/examples/notes` in
[vulpi-apps/vulpi](https://github.com/vulpi-apps/vulpi). It registers two
typed runtime commands through the real `vulpi.runtime`: `notes.save`
(payload is the note text, result is `ok`) and `notes.list` (payload is
ignored, result is the saved notes joined by `\n`). Both handlers are
backed by a shared persistent `NotesStore` and first check a
`vulpi.capabilities.PermissionSet` for their command, the `main` window,
and the `file://` origin. Only those two commands are granted in
`build_app`.

## Persistence

Notes persist through the `vulpi.plugins.storage` plugin — one JSON file
per key inside a single root directory: note *i* under key `note-<i>` and
the ordered count under `count`. The note file is written before the
count, so an interrupted save can only leave an uncounted orphan, never
a counted missing note. Ordering beyond the saved count, indexing,
search, and deletion are out of scope.

By default `main.v` runs headless through `runtime.MockBackend`: it
saves two fixed notes, lists them, shuts down, then simulates a restart
with a fresh backend, app, and store over the same data directory,
lists again, and prints a deterministic summary. The default data
directory is per-process under the system temp dir; set
`VULPI_NOTES_DATA_DIR` to keep notes in one chosen directory across
runs. A real application would choose a stable per-user application
data directory and pass the same path on every launch.

`index.html` is a plain frontend for a live webview host using the
`window.__vulpi__.invoke('notes.save'|'notes.list', ...)` bridge
pattern. The headless `main.v` does not load it.

## Setup

The `vulpi.*` modules must resolve, pinned to vulpi **v0.13.0** in CI.
Link the framework checkout once (same link `plugin-bridge` uses):

```bash
../plugin-bridge/setup.sh   # or: ../plugin-bridge/setup.sh /path/to/vulpi-apps/vulpi
```

## Run

```bash
v test notes/
v run notes/
```

Expected output is a single summary line:

```text
notes: count=2 notes="First note|Second note" after_restart_count=2 after_restart_notes="First note|Second note" state=stopped created=1 destroyed=1 (headless, no window opened, persistent via storage plugin)
```

## Verified and not verified

Verified headless at level 4 (unit tested) only: the real
`vulpi.runtime` lifecycle and command dispatch run on `MockBackend`,
`notes.save` appends and persists through the storage plugin, and a
fresh app/store over the same directory lists the same two notes after
the simulated restart (`main_test.v` covers persistence across a fresh
store, blank-note rejection, and capability denial without a grant).

Not verified: any live GUI. `index.html` is not loaded by the headless
run, and no real webview window, native bridge transport, or display
was exercised. Live GUI not verified.
