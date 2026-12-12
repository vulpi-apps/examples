const mediaListEl = document.getElementById("media-list");
const mediaCountEl = document.getElementById("media-count");
const grantCountEl = document.getElementById("grant-count");
const grantsBoxEl = document.getElementById("grants-box");
const activeTitleEl = document.getElementById("active-title");
const activeMimeEl = document.getElementById("active-mime");
const activeUrlEl = document.getElementById("active-url");
const previewMountEl = document.getElementById("preview-mount");
const rangeBoxEl = document.getElementById("range-box");
const windowBoxEl = document.getElementById("window-box");

let mediaItems = [];
let selectedItem = null;

function hasBridge() {
	return Boolean(window.__vulpi__ && typeof window.__vulpi__.invoke === "function");
}

async function invoke(cmd, payload) {
	if (!hasBridge()) {
		return null;
	}
	return window.__vulpi__.invoke(cmd, typeof payload === "string" ? payload : JSON.stringify(payload || {}));
}

function renderSelected() {
	if (!selectedItem) {
		return;
	}
	activeTitleEl.textContent = selectedItem.name;
	activeMimeEl.textContent = selectedItem.mime_type;
	activeUrlEl.textContent = selectedItem.asset_url || "(revoked)";
	previewMountEl.innerHTML = "";
	if (!selectedItem.asset_url) {
		const p = document.createElement("p");
		p.className = "hint";
		p.textContent = "Asset grant revoked — asset:// access is blocked (403).";
		previewMountEl.appendChild(p);
		return;
	}
	if (selectedItem.mime_type.startsWith("audio/")) {
		const audio = document.createElement("audio");
		audio.controls = true;
		audio.src = selectedItem.asset_url;
		previewMountEl.appendChild(audio);
	} else if (selectedItem.mime_type.startsWith("image/")) {
		const img = document.createElement("img");
		img.alt = selectedItem.name;
		img.src = selectedItem.asset_url;
		previewMountEl.appendChild(img);
	} else {
		const p = document.createElement("p");
		p.className = "hint";
		p.textContent = `${selectedItem.name} (${selectedItem.size} bytes)`;
		previewMountEl.appendChild(p);
	}
}

async function refreshLibrary() {
	if (!hasBridge()) {
		mediaItems = [
			{ name: "sine_440hz.wav", mime_type: "audio/wav", size: 4454, asset_url: "asset://localhost/fixtures/sine_440hz.wav" }, // DevSkim: ignore DS162092 (asset://localhost custom scheme URI preview stub)
			{ name: "spectrum.svg", mime_type: "image/svg+xml", size: 412, asset_url: "asset://localhost/fixtures/spectrum.svg" }, // DevSkim: ignore DS162092 (asset://localhost custom scheme URI preview stub)
			{ name: "checker.png", mime_type: "image/png", size: 120, asset_url: "asset://localhost/fixtures/checker.png" } // DevSkim: ignore DS162092 (asset://localhost custom scheme URI preview stub)
		];
	} else {
		const raw = await invoke("studio.list_media", "");
		mediaItems = JSON.parse(raw || "[]");
	}
	mediaCountEl.textContent = String(mediaItems.length);
	mediaListEl.innerHTML = "";
	for (const item of mediaItems) {
		const li = document.createElement("li");
		const btn = document.createElement("button");
		btn.type = "button";
		btn.textContent = `${item.name} (${item.mime_type})`;
		btn.addEventListener("click", () => {
			selectedItem = item;
			renderSelected();
		});
		li.appendChild(btn);
		mediaListEl.appendChild(li);
	}
	if (!selectedItem && mediaItems.length > 0) {
		selectedItem = mediaItems[0];
	}
	renderSelected();
	await refreshGrants();
}

async function refreshGrants() {
	if (!hasBridge()) {
		grantCountEl.textContent = "3";
		grantsBoxEl.textContent = "Preview mode (no native bridge attached).";
		return;
	}
	const raw = await invoke("grant.list", "");
	const grants = JSON.parse(raw || "[]");
	grantCountEl.textContent = String(grants.length);
	grantsBoxEl.textContent = JSON.stringify(grants, null, 2);
}

async function probeRange() {
	if (!selectedItem) return;
	if (!hasBridge()) {
		rangeBoxEl.textContent = "HTTP 206 Partial Content (bytes 0-15) preview";
		return;
	}
	try {
		const res = await invoke("studio.seek_range", {
			name: selectedItem.name,
			range: "bytes=0-15"
		});
		rangeBoxEl.textContent = JSON.stringify(JSON.parse(res), null, 2);
	} catch (err) {
		rangeBoxEl.textContent = "Range error: " + err.message;
	}
}

async function exportSelected() {
	if (!selectedItem || !hasBridge()) return;
	try {
		const res = await invoke("studio.export_media", { name: selectedItem.name });
		rangeBoxEl.textContent = "Exported: " + res;
	} catch (err) {
		rangeBoxEl.textContent = "Export error: " + err.message;
	}
}

async function grantSelected() {
	if (!selectedItem || !hasBridge()) return;
	await invoke("studio.grant_media", { name: selectedItem.name });
	await refreshLibrary();
}

async function revokeSelected() {
	if (!selectedItem || !hasBridge()) return;
	await invoke("studio.revoke_media", { name: selectedItem.name });
	selectedItem.asset_url = "";
	renderSelected();
	await refreshGrants();
}

async function refreshWindowTelemetry() {
	if (!hasBridge()) {
		windowBoxEl.textContent = "Window & monitor telemetry active under Vulpi runtime.";
		return;
	}
	const raw = await invoke("studio.window_telemetry", "");
	windowBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

document.getElementById("btn-refresh").addEventListener("click", () => refreshLibrary());
document.getElementById("btn-seek").addEventListener("click", () => probeRange());
document.getElementById("btn-export").addEventListener("click", () => exportSelected());
document.getElementById("btn-grant").addEventListener("click", () => grantSelected());
document.getElementById("btn-revoke").addEventListener("click", () => revokeSelected());
document.getElementById("btn-monitors").addEventListener("click", () => refreshWindowTelemetry());

window.addEventListener("load", async () => {
	await refreshLibrary();
	await refreshWindowTelemetry();
});
