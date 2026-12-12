const noteListEl = document.getElementById("note-list");
const noteCountEl = document.getElementById("note-count");
const noteNameEl = document.getElementById("note-name");
const noteBodyEl = document.getElementById("note-body");
const telemetryEl = document.getElementById("telemetry");
const streamStatusEl = document.getElementById("stream-status");
const streamLogEl = document.getElementById("stream-log");

function appendLog(line) {
	streamLogEl.textContent = (streamLogEl.textContent + "\n" + line).trim();
	streamLogEl.scrollTop = streamLogEl.scrollHeight;
}

async function refreshNotes() {
	const raw = await window.__vulpi__.invoke("studio.list_notes", "");
	const notes = JSON.parse(raw || "[]");
	noteCountEl.textContent = String(notes.length);
	noteListEl.innerHTML = "";
	for (const name of notes) {
		const li = document.createElement("li");
		const btn = document.createElement("button");
		btn.type = "button";
		btn.textContent = name;
		btn.addEventListener("click", () => loadNote(name));
		li.appendChild(btn);
		noteListEl.appendChild(li);
	}
}

async function loadNote(name) {
	noteNameEl.value = name;
	noteBodyEl.value = await window.__vulpi__.invoke("studio.read_note", JSON.stringify({ name }));
	appendLog("Opened " + name);
}

async function saveCurrentNote() {
	const name = noteNameEl.value.trim();
	const content = noteBodyEl.value;
	await window.__vulpi__.invoke("studio.save_note", JSON.stringify({ name, content }));
	appendLog("Saved " + name + " (" + content.length + " bytes)");
	await refreshNotes();
}

async function deleteCurrentNote() {
	const name = noteNameEl.value.trim();
	await window.__vulpi__.invoke("studio.delete_note", JSON.stringify({ name }));
	noteBodyEl.value = "";
	appendLog("Deleted " + name);
	await refreshNotes();
}

async function streamExport() {
	const channelId = "export-" + Date.now().toString(36);
	streamStatusEl.textContent = "Streaming...";
	let stopChannel = null;
	if (typeof window.__vulpi__.listenChannel === "function") {
		stopChannel = window.__vulpi__.listenChannel(channelId, {
			onData: (chunk) => appendLog("[channel data] " + JSON.stringify(chunk)),
			onEnd: () => {
				streamStatusEl.textContent = "Completed";
				appendLog("[channel end] " + channelId);
				if (stopChannel) stopChannel();
			},
			onError: (err) => {
				streamStatusEl.textContent = "Error";
				appendLog("[channel error] " + JSON.stringify(err));
				if (stopChannel) stopChannel();
			}
		});
	}
	const summary = await window.__vulpi__.invoke("studio.stream_export", JSON.stringify({
		channel_id: channelId
	}));
	appendLog("Export summary: " + summary);
}

async function refreshTelemetry() {
	const raw = await window.__vulpi__.invoke("studio.system_info", "");
	telemetryEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

async function toggleTheme() {
	const next = document.body.dataset.theme === "dark" ? "light" : "dark";
	document.body.dataset.theme = next;
	await window.__vulpi__.invoke("studio.pref_set", JSON.stringify({
		key: "theme",
		value: next
	}));
}

document.getElementById("btn-new").addEventListener("click", () => {
	noteNameEl.value = "note-" + Date.now().toString(36) + ".md";
	noteBodyEl.value = "# New Note\n\n";
});
document.getElementById("btn-save").addEventListener("click", () => saveCurrentNote().catch((e) => appendLog("Error: " + e.message)));
document.getElementById("btn-delete").addEventListener("click", () => deleteCurrentNote().catch((e) => appendLog("Error: " + e.message)));
document.getElementById("btn-export").addEventListener("click", () => streamExport().catch((e) => appendLog("Error: " + e.message)));
document.getElementById("btn-theme").addEventListener("click", () => toggleTheme().catch((e) => appendLog("Error: " + e.message)));

if (window.__vulpi__ && typeof window.__vulpi__.listen === "function") {
	window.__vulpi__.listen("menu:action", (id) => {
		appendLog("[native menu:action] " + JSON.stringify(id));
		if (id === "file_new") document.getElementById("btn-new").click();
		if (id === "file_export") document.getElementById("btn-export").click();
		if (id === "view_theme") document.getElementById("btn-theme").click();
	});
	window.__vulpi__.listen("studio:ready", (payload) => {
		appendLog("[studio:ready] " + JSON.stringify(payload));
	});
}

window.addEventListener("load", async () => {
	try {
		const theme = await window.__vulpi__.invoke("studio.pref_get", JSON.stringify({ key: "theme" }));
		if (theme === "light" || theme === "dark") {
			document.body.dataset.theme = theme;
		}
	} catch (_) {}
	await refreshNotes().catch((e) => appendLog("Notes error: " + e.message));
	await refreshTelemetry().catch((e) => appendLog("Telemetry error: " + e.message));
});
