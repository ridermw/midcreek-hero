// Plays the exported web game in a real browser and checks that only one copy sounds at a time.
// Usage: node tests/audio_guard_browser_test.mjs <playwright-core path> <game url> [chromium|webkit] [phone]
// Needs Playwright and a served build/web. Not part of CI. Audio is read from the Web Audio graph.
import assert from "node:assert/strict";

const [playwrightPath, url, engine = "chromium", phone] = process.argv.slice(2);
assert.ok(playwrightPath && url);
const playwright = await import(playwrightPath);
const browser = await playwright[engine].launch(engine === "chromium"
  ? {executablePath: process.env.CHROME ?? "/usr/bin/google-chrome", args: ["--no-sandbox", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"]} : {});
const context = await browser.newContext(phone
  ? {viewport: {width: 844, height: 390}, hasTouch: true, isMobile: engine !== "firefox"} : {viewport: {width: 1280, height: 720}});

// Records every buffer source and the gain each one reaches the speakers with.
function instrument() {
  const edges = new Map(), live = new Set();
  const connect = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (to, ...rest) {
    if (!edges.has(this)) edges.set(this, new Set());
    edges.get(this).add(to);
    return connect.call(this, to, ...rest);
  };
  const disconnect = AudioNode.prototype.disconnect;
  AudioNode.prototype.disconnect = function (to, ...rest) {
    if (to) edges.get(this)?.delete(to); else edges.delete(this);
    return disconnect.call(this, to, ...rest);
  };
  const reach = (node, seen = new Set()) => {
    if (seen.has(node)) return 0;
    seen.add(node);
    const gain = node instanceof GainNode ? node.gain.value : 1;
    let best = 0;
    for (const next of edges.get(node) ?? []) best = Math.max(best, next instanceof AudioDestinationNode ? 1 : reach(next, new Set(seen)));
    return gain * best;
  };
  const start = AudioBufferSourceNode.prototype.start;
  AudioBufferSourceNode.prototype.start = function (...args) {
    live.add(this);
    this.addEventListener("ended", () => live.delete(this));
    return start.apply(this, args);
  };
  const contexts = [];
  const Base = window.AudioContext;
  window.AudioContext = class extends Base { constructor(...a) { super(...a); contexts.push(this); } };
  window.__sound = {
    tracks: () => [...live].filter(n => n.buffer?.duration > 3).map(n => ({seconds: Math.round(n.buffer.duration), gain: +reach(n).toFixed(2), running: n.context.state === "running"})),
    audible: () => [...live].filter(n => n.buffer?.duration > 3 && n.context.state === "running" && reach(n) > 0.001).length,
    state: () => contexts.map(c => c.state),
  };
}
async function open() {
  const page = await context.newPage();
  await page.addInitScript(instrument);
  await page.goto(url);
  await page.waitForFunction(() => document.querySelector("#canvas") && !document.querySelector("#status"), null, {timeout: 60000});
  await page.waitForTimeout(1500);
  return page;
}
const audible = page => page.evaluate(() => window.__sound.audible());
const settle = page => page.waitForTimeout(700);
async function enterLevel(page) {
  await page.keyboard.press("Enter");
  await page.waitForTimeout(1200);
  await page.keyboard.press("Enter");
  await page.waitForTimeout(1200);
  await page.keyboard.press("Enter");
  await page.waitForTimeout(2500);
}
async function hide(page, hidden) {
  await page.evaluate(hidden => {
    for (const key of ["hidden"]) Object.defineProperty(document, key, {value: hidden, configurable: true});
    Object.defineProperty(document, "visibilityState", {value: hidden ? "hidden" : "visible", configurable: true});
    document.dispatchEvent(new Event("visibilitychange"));
  }, hidden);
  await settle(page);
}
const results = [];
const check = (name, ok, detail) => { results.push({name, ok}); console.log(ok ? "PASS" : "FAIL", name, detail ?? ""); };

const a = await open();
await enterLevel(a);
const before = await a.evaluate(() => window.__sound.tracks());
check("level 01 plays exactly one track", before.length === 1 && before[0].gain > 0 && before[0].running, JSON.stringify(before));

await hide(a, true);
check("hiding the page silences level 01", await audible(a) === 0);
await a.keyboard.press("Enter");
await a.waitForTimeout(500);
check("a key press while hidden does not bring sound back", await audible(a) === 0);
await hide(a, false);
const shown = await a.evaluate(() => window.__sound.tracks());
check("showing the page brings back exactly one track at the slider volume", shown.length === 1 && shown[0].running && Math.abs(shown[0].gain - before[0].gain) < 0.01, JSON.stringify(shown));

await a.evaluate(() => dispatchEvent(new PageTransitionEvent("pagehide", {persisted: true})));
await settle(a);
check("leaving the page silences it", await audible(a) === 0);
await a.evaluate(() => dispatchEvent(new PageTransitionEvent("pageshow", {persisted: true})));
await settle(a);
check("a page restored from the back and forward cache sounds again, once", await audible(a) === 1);

// Hide in the middle of the 0.5 s crossfade into the next track.
await a.keyboard.press("Escape");
await a.waitForTimeout(300);
await a.keyboard.press("ArrowDown");
await a.keyboard.press("ArrowDown");
await a.keyboard.press("Enter");
await hide(a, true);
await a.waitForTimeout(1500);
check("hiding during a track change keeps everything silent", await audible(a) === 0);
await hide(a, false);
await a.waitForTimeout(1500);
check("showing it again leaves at most one track", (await audible(a)) <= 1, JSON.stringify(await a.evaluate(() => window.__sound.tracks())));

// A second copy of the game.
const b = await open();
// The first key only unlocks audio. Once the title music plays, go to Settings.
await b.bringToFront();
await b.evaluate(() => document.getElementById("canvas").focus());
await b.keyboard.press("Shift");
await b.waitForFunction(() => window.__sound.audible() === 1, null, {timeout: 20000});
for (const key of ["ArrowDown", "ArrowDown", "Enter"]) {
  await b.keyboard.press(key);
  await b.waitForTimeout(600);
}
await b.waitForTimeout(1000);
check("the older copy goes silent when a newer one opens", await audible(a) === 0 && (await a.evaluate(() => window.__sound.state())).every(s => s !== "running"));
check("the newest copy has the sound", await audible(b) === 1);
await b.bringToFront();
// Slider keys land only once the screen has focus, so keep pressing until the music is at 0.
for (let i = 0; i < 12 && (await b.evaluate(() => window.__sound.tracks())).some(t => t.gain > 0); i++) {
  for (let j = 0; j < 8; j++) await b.keyboard.press("ArrowLeft");
  await b.waitForTimeout(800);
}
check("with Music at 0 two copies are totally silent", await audible(a) + await audible(b) === 0, JSON.stringify([await a.evaluate(() => window.__sound.tracks()), await b.evaluate(() => window.__sound.tracks())]));
await a.bringToFront();
if (phone) { const bx = await a.evaluate(() => [innerWidth/2, innerHeight/2]); await a.touchscreen.tap(bx[0], bx[1]); } else await a.mouse.click(640, 360);
await a.waitForTimeout(1000);
check("tapping the older copy swaps them", await audible(a) === 1 && (await b.evaluate(() => window.__sound.state())).every(s => s !== "running") && (await a.evaluate(() => window.__sound.state())).includes("running"));

await browser.close();
const failed = results.filter(r => !r.ok);
if (failed.length) { console.error(failed.length + " check(s) failed."); process.exit(1); }
