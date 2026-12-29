// Boot the web build in a headless Chrome (started with --remote-debugging-port=9222), let the
// autopilot race, and write the console, frame times and screenshots.
//   node tools/web_smoke.mjs "http://127.0.0.1:8060/index.html?DR_AUTOPILOT=1" <out dir> [seconds of racing]
import { writeFileSync } from "node:fs";
const [, , url, outDir, stay = "30"] = process.argv;
const sleep = ms => new Promise(r => setTimeout(r, ms));
let targets = [];
for (let i = 0; i < 40 && !targets.length; i++) {
  try { targets = (await (await fetch("http://127.0.0.1:9222/json")).json()).filter(t => t.type === "page"); } catch {}
  if (!targets.length) await sleep(250);
}
const ws = new WebSocket(targets[0].webSocketDebuggerUrl);
await new Promise(r => (ws.onopen = r));
let id = 0; const pending = new Map(), log = [], t0 = Date.now();
const since = () => ((Date.now() - t0) / 1000).toFixed(1);
const note = s => log.push(`${since()} ${s}`);
const save = () => writeFileSync(`${outDir}/console.txt`, log.join("\n") + "\n");
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result ?? m.error); pending.delete(m.id); return; }
  if (m.method === "Runtime.consoleAPICalled") note(`[${m.params.type}] ` + m.params.args.map(a => a.value ?? a.description ?? "").join(" "));
  if (m.method === "Runtime.exceptionThrown") note("[EXCEPTION] " + (m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text));
  if (m.method === "Inspector.targetCrashed") { note("[CRASHED]"); save(); process.exit(1); }
};
const send = (method, params = {}) => Promise.race([sleep(20000), new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); })]);
const run = async js => (await send("Runtime.evaluate", { expression: js, awaitPromise: true }))?.result?.value;
const shot = async name => { const r = await send("Page.captureScreenshot", { format: "jpeg", quality: 85 }); if (r?.data) writeFileSync(`${outDir}/${name}.jpg`, Buffer.from(r.data, "base64")); };
await send("Runtime.enable"); await send("Page.enable"); await send("Inspector.enable");
await send("Emulation.setDeviceMetricsOverride", { width: Number(process.env.W ?? 1280), height: Number(process.env.H ?? 720), deviceScaleFactor: 1, mobile: false });
await send("Page.navigate", { url });
// KEYS=1: from the title to a race by keyboard, then hold the throttle (open the page without DR_AUTOPILOT).
if (process.env.KEYS) {
  const key = async (type, k, code, vk) => send("Input.dispatchKeyEvent", { type, key: k, code, windowsVirtualKeyCode: vk, text: type === "keyDown" && k.length === 1 ? k : undefined });
  await sleep(14000); await shot("title");
  for (let i = 1; i <= 3; i++) { await key("keyDown", "Enter", "Enter", 13); await sleep(120); await key("keyUp", "Enter", "Enter", 13); await sleep(2500); await shot(`menu_${i}`); }
  await sleep(9000); await key("keyDown", "w", "KeyW", 87); await sleep(9000); await shot("driving"); await key("keyUp", "w", "KeyW", 87);
  save(); ws.close(); process.exit(0);
}
const seen = re => log.some(l => re.test(l));
for (let i = 0; i < 180 && !seen(/ t=\d+ fps/) && !seen(/EXCEPTION/); i++) await sleep(500);
note(seen(/ t=\d+ fps/) ? "racing" : "never got to racing"); save();
// CALLS=1: how many graphics calls one frame makes, and where the slow synchronous ones come from.
if (process.env.CALLS) {
  note("calls " + await run(`new Promise(done => { const P = WebGL2RenderingContext.prototype, n = {}, from = {}, old = {};
    for (const k of Object.getOwnPropertyNames(P)) { const d = Object.getOwnPropertyDescriptor(P, k); if (typeof d.value !== "function") continue; old[k] = d.value;
      P[k] = function (...a) { n[k] = (n[k] ?? 0) + 1; if (/^(check|getP|getShader|getError|readP)/.test(k)) { const w = k + "(" + (k === "getParameter" ? a[0] : "") + ") " + new Error().stack.split("\\n").slice(2, 7).map(l => l.trim().split(" ")[1]).join("<"); from[w] = (from[w] ?? 0) + 1; } return old[k].apply(this, a); }; }
    let f = 0; const t = () => { if (++f < 40) return requestAnimationFrame(t); for (const k in old) P[k] = old[k];
      const top = o => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, 16).map(([k, v]) => (v / 40).toFixed(1) + " " + k).join("\\n    "); done("a frame:\\n    " + top(n) + "\\n  slow ones:\\n    " + top(from)); }; requestAnimationFrame(t); })`));
}
// PROFILE=1: which functions the time goes to, over six seconds of racing.
if (process.env.PROFILE) {
  await send("Profiler.enable"); await send("Profiler.start"); await sleep(6000);
  const p = (await send("Profiler.stop"))?.profile;
  if (p) {
    const self = new Map(), name = new Map(p.nodes.map(n => [n.id, n.callFrame.functionName || "(anonymous)"]));
    p.samples.forEach((s, i) => { const k = name.get(s); self.set(k, (self.get(k) ?? 0) + p.timeDeltas[i]); });
    const all = [...self.values()].reduce((a, b) => a + b, 0);
    [...self].sort((a, b) => b[1] - a[1]).slice(0, 30).forEach(([k, v]) => note(`profile ${(100 * v / all).toFixed(1)}% ${k}`));
  }
}
for (let at = 0, n = 1; at < Number(stay); at += 6, n++) {
  const f = await run(`new Promise(r => { const d = []; let p = performance.now(); const f = t => { const n = performance.now(); d.push(n - p); p = n;
    if (d.reduce((a, b) => a + b, 0) < 4000) requestAnimationFrame(f); else { d.sort((a, b) => a - b); r((1000 * d.length / d.reduce((a, b) => a + b, 0)).toFixed(0) + " frames a second, slowest 1% " + d[Math.floor(d.length * 0.99)].toFixed(0) + " ms, memory " + (performance.memory.usedJSHeapSize / 1e6).toFixed(0) + " MB"); } }; requestAnimationFrame(f); })`);
  note(`frames: ${f}`); await shot(`race_${n}`); save();
}
ws.close(); process.exit(0);
