const streamBadgeEl = document.getElementById("stream-badge");
const streamBoxEl = document.getElementById("stream-box");
const dlBadgeEl = document.getElementById("dl-badge");
const dlBoxEl = document.getElementById("dl-box");
const idleBadgeEl = document.getElementById("idle-badge");
const idleBoxEl = document.getElementById("idle-box");

function hasBridge() {
	return Boolean(window.__vulpi__ && typeof window.__vulpi__.invoke === "function");
}

async function invoke(cmd, payload) {
	if (!hasBridge()) {
		return null;
	}
	return window.__vulpi__.invoke(cmd, typeof payload === "string" ? payload : JSON.stringify(payload || {}));
}

async function runSse() {
	if (!hasBridge()) {
		streamBadgeEl.textContent = "Preview";
		streamBoxEl.textContent = "SSE channel streaming active under Vulpi runtime.";
		return;
	}
	const channelId = "sse-" + Date.now().toString(36);
	streamBadgeEl.textContent = "Streaming...";
	streamBoxEl.textContent = "";
	let stop = null;
	if (typeof window.__vulpi__.listenChannel === "function") {
		stop = window.__vulpi__.listenChannel(channelId, {
			onData: (chunk) => {
				streamBoxEl.textContent += "[channel:data] " + JSON.stringify(chunk) + "\n";
			},
			onEnd: () => {
				streamBadgeEl.textContent = "Completed";
				streamBoxEl.textContent += "[channel:end]\n";
				if (stop) stop();
			},
			onError: (err) => {
				streamBadgeEl.textContent = "Error";
				streamBoxEl.textContent += "[channel:error] " + JSON.stringify(err) + "\n";
				if (stop) stop();
			}
		});
	}
	const raw = await invoke("bench.stream_sse", { channel_id: channelId });
	streamBoxEl.textContent += "Result: " + raw + "\n";
}

async function runDownload() {
	if (!hasBridge()) {
		dlBadgeEl.textContent = "Preview";
		dlBoxEl.textContent = "Atomic 0600 disk download active under Vulpi runtime.";
		return;
	}
	const raw = await invoke("bench.download_atomic", { filename: "artifact.bin" });
	dlBadgeEl.textContent = "Downloaded";
	dlBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

async function runBinary() {
	if (!hasBridge()) {
		dlBadgeEl.textContent = "Preview";
		dlBoxEl.textContent = "Binary IPC vulpi://ipc-bin/ active under Vulpi runtime.";
		return;
	}
	const raw = await invoke("bench.binary_ipc", "");
	dlBadgeEl.textContent = "Binary Staged";
	dlBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

async function runIdleAndOpener() {
	if (!hasBridge()) {
		idleBadgeEl.textContent = "Preview";
		idleBoxEl.textContent = "Opener URL validation & user_idle_ms active under Vulpi runtime.";
		return;
	}
	const raw = await invoke("bench.system_signals", "");
	idleBadgeEl.textContent = "Telemetry OK";
	idleBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

document.getElementById("btn-sse").addEventListener("click", () => runSse().catch((e) => { streamBoxEl.textContent = e.message; }));
document.getElementById("btn-download").addEventListener("click", () => runDownload().catch((e) => { dlBoxEl.textContent = e.message; }));
document.getElementById("btn-binary").addEventListener("click", () => runBinary().catch((e) => { dlBoxEl.textContent = e.message; }));
document.getElementById("btn-idle").addEventListener("click", () => runIdleAndOpener().catch((e) => { idleBoxEl.textContent = e.message; }));

window.addEventListener("load", async () => {
	await runIdleAndOpener();
});
