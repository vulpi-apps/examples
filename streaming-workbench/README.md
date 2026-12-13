# Streaming Workbench (Reference App C)

Demonstrates Vulpi's streaming HTTP, atomic download, binary IPC,
opener, and user idle APIs against a deterministic local loopback
HTTP/SSE fixture server:

- **SSE & chunked HTTP over `ipc.Channel`:** Streams `text/event-stream`
  chunks with credit-based backpressure and clean `http.cancel`
  mid-stream cancellation.
- **Direct-to-disk atomic `0600` downloads:** Uses `http.download` into
  `ScopedFs` with `max_bytes` and `content_types` enforcement (failing
  closed with zero partial artifacts on violation).
- **Binary IPC & system signals:** Stages binary payloads at
  `vulpi://ipc-bin/` and integrates `plugins.opener` + `plugins.idle`.

## Run and test

```bash
v test streaming-workbench/
v run streaming-workbench/
xvfb-run -a v run streaming-workbench/ -- --smoke
```
