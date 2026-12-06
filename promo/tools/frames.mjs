// Dumps every frame of a Motion film to PNGs through Chrome DevTools (no ffmpeg needed).
// usage: node frames.mjs <index.html> <outDir> [fps=30]
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
const [, , file, out, fpsArg] = process.argv; const fps = +(fpsArg || 30);
mkdirSync(out, { recursive: true });
const port = 9334, prof = tmpdir() + '/sb-frames-chrome';
const ch = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=' + port,
  '--allow-file-access-from-files', '--hide-scrollbars', '--force-color-profile=srgb', '--user-data-dir=' + prof, '--window-size=1080,1920', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
await sleep(1500);
const tabs = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
const ws = new WebSocket(tabs.find((t) => t.type === 'page').webSocketDebuggerUrl);
let id = 0; const pend = {};
const send = (method, params = {}) => new Promise((r) => { const i = ++id; pend[i] = r; ws.send(JSON.stringify({ id: i, method, params })); });
ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id && pend[d.id]) pend[d.id](d.result); };
await new Promise((r) => (ws.onopen = r));
await send('Emulation.setDeviceMetricsOverride', { width: 1080, height: 1920, deviceScaleFactor: 1, mobile: false });
await send('Page.navigate', { url: 'file://' + file });
const ev = (expression) => send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
await sleep(800);
await ev('window.__ready');
const dur = (await ev('window.__duration')).result.value;
const n = Math.round(dur * fps);
for (let f = 0; f < n; f++) {
  await ev(`window.__seek(${f / fps})`);
  const shot = await send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: 1080, height: 1920, scale: 1 } });
  writeFileSync(`${out}/f${String(f).padStart(4, '0')}.png`, Buffer.from(shot.data, 'base64'));
  if (f % 100 === 0) console.log('frame', f, '/', n);
}
console.log('done', n, 'frames');
ch.kill(); process.exit(0);
