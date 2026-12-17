const outEl = document.getElementById('output');
const eventsEl = document.getElementById('events');
const audioEl = document.getElementById('audio-player');

async function callBridge(cmd, payload) {
  try {
    const res = await window.__vulpi__.invoke(cmd, payload);
    if (outEl) {
      outEl.textContent = typeof res === 'string' ? res : JSON.stringify(res, null, 2);
    }
    return res;
  } catch (err) {
    if (outEl) {
      outEl.textContent = 'Error / Unsupported: ' + (err && err.message ? err.message : String(err));
    }
    return null;
  }
}

document.getElementById('btn-sb-light')?.addEventListener('click', () =>
  callBridge('window.set_status_bar', { style: 'light', background: '#0f172a', overlay: true, visible: true })
);
document.getElementById('btn-sb-dark')?.addEventListener('click', () =>
  callBridge('window.set_status_bar', { style: 'dark', background: '#f8fafc', overlay: false, visible: true })
);
document.getElementById('btn-perm-cam')?.addEventListener('click', () =>
  callBridge('permissions.check', { permission: 'camera' })
);
document.getElementById('btn-perm-req')?.addEventListener('click', () =>
  callBridge('permissions.request', { permission: 'notifications' })
);
document.getElementById('btn-haptics')?.addEventListener('click', () =>
  callBridge('haptics.impact', { style: 'medium' })
);
document.getElementById('btn-share')?.addEventListener('click', () =>
  callBridge('share.share', { title: 'Vulpi Mobile Showcase', text: 'Built with Vulpi v0.18.0', url: 'https://github.com/vulpi-apps/vulpi' })
);
document.getElementById('btn-bio')?.addEventListener('click', () =>
  callBridge('biometrics.authenticate', { reason: 'Verify identity', allow_device_credential: true })
);
document.getElementById('btn-denied')?.addEventListener('click', () =>
  callBridge('fs.read', { path: '/etc/passwd' })
);
document.getElementById('btn-geo')?.addEventListener('click', () =>
  callBridge('geolocation.get_current_position', { enable_high_accuracy: true })
);
document.getElementById('btn-kb-show')?.addEventListener('click', () =>
  callBridge('keyboard.show', {})
);
document.getElementById('btn-scan-qr')?.addEventListener('click', () =>
  callBridge('camera.scan_barcode', { formats: ['qr'] })
);
document.getElementById('btn-snapshot')?.addEventListener('click', () =>
  callBridge('webview.capture_snapshot', { format: 'png', quality: 90 })
);
document.getElementById('btn-range')?.addEventListener('click', async () => {
  const res = await callBridge('showcase.range_probe', { range: 'bytes=0-15' });
  try {
    const parsed = typeof res === 'string' ? JSON.parse(res) : res;
    if (parsed && parsed.url && audioEl instanceof HTMLAudioElement) {
      audioEl.src = parsed.url;
    }
  } catch (_err) {}
});
document.getElementById('btn-binary')?.addEventListener('click', () =>
  callBridge('showcase.binary_roundtrip', { label: 'mobile-showcase-payload' })
);
document.getElementById('btn-summary')?.addEventListener('click', () =>
  callBridge('showcase.summary', {})
);

if (window.__vulpi__ && typeof window.__vulpi__.listen === 'function') {
  const log = [];
  window.__vulpi__.listen('deep-link://new-url', (payload) => {
    log.push({ event: 'deep-link://new-url', payload });
    if (eventsEl) eventsEl.textContent = JSON.stringify(log, null, 2);
  });
  window.__vulpi__.listen('mobile:back_pressed', (payload) => {
    log.push({ event: 'mobile:back_pressed', payload });
    if (eventsEl) eventsEl.textContent = JSON.stringify(log, null, 2);
  });
}
