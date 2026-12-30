// A browser joins a native host's race, in a headless Chrome started with --remote-debugging-port=9222:
// past the certificate warning, Enter on "Join the game", then the autopilot drives.
//   node tools/web_join.mjs https://<this computer's address>:8063 <out dir> [seconds to stay]
// Host: DR_AUTOPILOT=1 DR_NET=host DR_NET_BROWSERS=1 DR_NET_PLAYERS=2 godot --headless --path . --max-fps 60 tools/net_probe.tscn
import { writeFileSync } from "node:fs";
const [, , base, outDir, stay = "55"] = process.argv;
const sleep = ms => new Promise(r => setTimeout(r, ms));
let targets = [];
for (let i = 0; i < 40 && !targets.length; i++) {
  try { targets = (await (await fetch("http://127.0.0.1:9222/json")).json()).filter(t => t.type === "page"); } catch {}
  if (!targets.length) await sleep(250);
}
const ws = new WebSocket(targets[0].webSocketDebuggerUrl);
await new Promise(r => (ws.onopen = r));
let id = 0; const pending = new Map(), log = [], t0 = Date.now();
const note = s => { log.push(`${((Date.now() - t0) / 1000).toFixed(1)} ${s}`); };
ws.onmessage = e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result ?? m.error); pending.delete(m.id); return; }
  if (m.method === "Runtime.consoleAPICalled") note(`[${m.params.type}] ` + m.params.args.map(a => a.value ?? a.description ?? "").join(" "));
  if (m.method === "Runtime.exceptionThrown") note("[EXCEPTION] " + (m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text));
};
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const run = async js => (await send("Runtime.evaluate", { expression: js, awaitPromise: true })).result?.value;
const shot = async name => { const r = await send("Page.captureScreenshot", { format: "png" }); if (r.data) writeFileSync(`${outDir}/${name}.png`, Buffer.from(r.data, "base64")); };
const key = async (k, vk) => {
  await send("Input.dispatchKeyEvent", { type: "keyDown", key: k, code: k.length === 1 ? "Key" + k.toUpperCase() : k, windowsVirtualKeyCode: vk, text: k.length === 1 ? k : "\r" });
  await sleep(60);
  await send("Input.dispatchKeyEvent", { type: "keyUp", key: k, code: k.length === 1 ? "Key" + k.toUpperCase() : k, windowsVirtualKeyCode: vk });
};
await send("Runtime.enable"); await send("Page.enable");
await send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 720, deviceScaleFactor: 1, mobile: false });
await send("Page.navigate", { url: base + "/?join&DR_AUTOPILOT=1" });
await sleep(1500); await shot("1_warning");
note("title before: " + await run("document.title"));
for (const c of "thisisunsafe") await key(c, c.toUpperCase().charCodeAt(0));   // Chrome's own way past the warning, for keyboards
await sleep(1500);
note("title after: " + await run("document.title") + ", secure page: " + await run("window.isSecureContext"));
const seen = s => log.some(l => l.includes(s));
for (let i = 0; i < 80 && !seen("Music:"); i++) await sleep(500);   // the title screen is up
await sleep(4000); await shot("2_join");
await key("Enter", 13); await sleep(2000); await shot("3_lobby");
note("pressed join");
// Every freeze the player would see, with when it happened.
await run("{ let p = performance.now(); const f = () => { const n = performance.now(); if (n - p > 120) console.log('Freeze: ' + (n - p).toFixed(0) + ' ms'); p = n; requestAnimationFrame(f); }; f(); }");
for (let i = 0; i < Number(stay) && !seen("Result:"); i++) {
  await sleep(1000);
  if (i === 25 && !process.env.NO_SHOT) await shot("4_race");   // a picture is itself a short freeze
  if (i === 30) note("frames per second: " + await run("new Promise(r => { let n = 0, t = performance.now(); const f = () => { n++; performance.now() - t > 3000 ? r((n / 3).toFixed(0)) : requestAnimationFrame(f); }; f(); })"));
}
await sleep(3500); await shot("5_result");
writeFileSync(`${outDir}/console.txt`, log.join("\n") + "\n");
ws.close(); process.exit(0);
