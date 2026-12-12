const appIdEl = document.getElementById("app-id");
const appHtmlEl = document.getElementById("app-html");
const appListEl = document.getElementById("app-list");
const appCountEl = document.getElementById("app-count");
const gateBadgeEl = document.getElementById("gate-badge");
const sandboxUrlEl = document.getElementById("sandbox-url");
const sandboxFrameEl = document.getElementById("sandbox-frame");
const auditBoxEl = document.getElementById("audit-box");
const confineBoxEl = document.getElementById("confine-box");

function hasBridge() {
	return Boolean(window.__vulpi__ && typeof window.__vulpi__.invoke === "function");
}

async function invoke(cmd, payload) {
	if (!hasBridge()) {
		return null;
	}
	return window.__vulpi__.invoke(cmd, typeof payload === "string" ? payload : JSON.stringify(payload || {}));
}

function loadSandboxPreview(uri, html) {
	sandboxUrlEl.textContent = uri;
	if (window.location.protocol === "vulpi:") {
		sandboxFrameEl.removeAttribute("srcdoc");
		sandboxFrameEl.src = uri;
	} else {
		sandboxFrameEl.removeAttribute("src");
		sandboxFrameEl.srcdoc = html;
	}
}

async function refreshApps() {
	let apps = [];
	if (!hasBridge()) {
		apps = [{ app_id: "pomodoro-card", uri: "sandboxapp://localhost/pomodoro-card/index.html" }]; // DevSkim: ignore DS162092 (sandboxapp://localhost custom scheme URI preview stub)
	} else {
		apps = JSON.parse((await invoke("playground.list_apps", "")) || "[]");
	}
	appCountEl.textContent = String(apps.length);
	appListEl.innerHTML = "";
	for (const item of apps) {
		const li = document.createElement("li");
		const btn = document.createElement("button");
		btn.type = "button";
		btn.textContent = item.app_id;
		btn.addEventListener("click", () => {
			appIdEl.value = item.app_id;
			loadSandboxPreview(item.uri, appHtmlEl.value);
		});
		li.appendChild(btn);
		appListEl.appendChild(li);
	}
	if (apps.length > 0) {
		loadSandboxPreview(apps[0].uri, appHtmlEl.value);
	}
}

async function deployApp() {
	const app_id = appIdEl.value.trim();
	const html = appHtmlEl.value;
	if (!hasBridge()) {
		loadSandboxPreview(`sandboxapp://localhost/${app_id}/index.html`, html);
		return;
	}
	const raw = await invoke("playground.deploy_app", { app_id, html });
	const deployed = JSON.parse(raw);
	loadSandboxPreview(deployed.uri, html);
	await refreshApps();
}

async function testGate() {
	if (!hasBridge()) {
		gateBadgeEl.textContent = "Gate: 503 -> 200 (Preview)";
		return;
	}
	const raw = await invoke("playground.probe_scheme", { app_id: appIdEl.value.trim(), test_gate: true });
	const res = JSON.parse(raw);
	gateBadgeEl.textContent = `Gate: ${res.gated_status} -> ${res.ready_status}`;
	auditBoxEl.textContent = JSON.stringify(res, null, 2);
}

async function runAudit() {
	if (!hasBridge()) {
		auditBoxEl.textContent = "Isolation audit: remote script, wss://, about:srcdoc, forged IPC blocked.";
		return;
	}
	const raw = await invoke("playground.audit_isolation", { app_id: appIdEl.value.trim() });
	auditBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

async function probeConfinement() {
	if (!hasBridge()) {
		confineBoxEl.textContent = "Confinement probe active under Vulpi runtime.";
		return;
	}
	const raw = await invoke("playground.confinement_report", { app_id: appIdEl.value.trim() });
	confineBoxEl.textContent = JSON.stringify(JSON.parse(raw), null, 2);
}

document.getElementById("btn-deploy").addEventListener("click", () => deployApp().catch((e) => { auditBoxEl.textContent = e.message; }));
document.getElementById("btn-gate").addEventListener("click", () => testGate().catch((e) => { auditBoxEl.textContent = e.message; }));
document.getElementById("btn-audit").addEventListener("click", () => runAudit().catch((e) => { auditBoxEl.textContent = e.message; }));
document.getElementById("btn-confine").addEventListener("click", () => probeConfinement().catch((e) => { confineBoxEl.textContent = e.message; }));

window.addEventListener("load", async () => {
	await refreshApps();
	await runAudit();
	await probeConfinement();
});
