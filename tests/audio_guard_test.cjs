const {test} = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");
const {installAudioGuard} = require(path.join(__dirname, "../web/mobile.js"));

class Target {
  constructor() { this.handlers = new Map(); }
  addEventListener(name, handler) { this.handlers.set(name, [...(this.handlers.get(name) ?? []), handler]); }
  fire(name, event = {}) { for (const handler of this.handlers.get(name) ?? []) handler(event); }
}

// BroadcastChannel copies share one bus, as pages of one browser do.
function bus() {
  const members = new Set();
  return class FakeChannel {
    constructor() { this.owner = null; members.add(this); }
    postMessage(data) { for (const member of members) if (member !== this) member.onmessage?.({data}); }
  };
}

function page(Channel) {
  const doc = Object.assign(new Target(), {hidden: false, visibilityState: "visible"});
  const win = Object.assign(new Target(), {BroadcastChannel: Channel});
  class AudioContext extends Target {
    constructor() { super(); this.state = "suspended"; }
    resume() { this.state = "running"; return Promise.resolve(); }
    suspend() { this.state = "suspended"; return Promise.resolve(); }
  }
  win.AudioContext = AudioContext;
  installAudioGuard(win, doc);
  const context = new win.AudioContext();
  return {
    win, doc, context,
    // The game unlocks audio on its first input; the engine resumes on its own too.
    tap() { doc.fire("pointerdown"); context.resume(); },
    setHidden(value) {
      doc.hidden = value;
      doc.visibilityState = value ? "hidden" : "visible";
      doc.fire("visibilitychange");
    },
  };
}

test("hiding the page silences the game and showing it brings the sound back", () => {
  const a = page(bus());
  a.tap();
  assert.equal(a.context.state, "running");
  a.setHidden(true);
  assert.equal(a.context.state, "suspended");
  a.tap();
  a.context.resume();
  assert.equal(a.context.state, "suspended", "the game's own unlock must not bring sound back while hidden");
  a.setHidden(false);
  assert.equal(a.context.state, "running");
});

test("an interrupted context resumes when the page is shown again", () => {
  const a = page(bus());
  a.tap();
  a.setHidden(true);
  a.context.state = "interrupted";
  a.setHidden(false);
  assert.equal(a.context.state, "running");
});

test("a page that was hidden before its first tap stays silent until the player taps", () => {
  const a = page(bus());
  a.setHidden(true);
  a.setHidden(false);
  assert.equal(a.context.state, "suspended");
  a.tap();
  assert.equal(a.context.state, "running");
});

test("a page restored from the back and forward cache sounds again", () => {
  const a = page(bus());
  a.tap();
  a.win.fire("pagehide");
  assert.equal(a.context.state, "suspended");
  a.context.resume();
  assert.equal(a.context.state, "suspended");
  a.win.fire("pageshow", {persisted: true});
  assert.equal(a.context.state, "running");
});

test("only the newest of two pages sounds, and tapping the older one swaps them", t => {
  let now = 1000;
  t.mock.method(Date, "now", () => ++now);
  const Channel = bus();
  const older = page(Channel);
  older.tap();
  assert.equal(older.context.state, "running");
  const newer = page(Channel);
  newer.tap();
  assert.equal(older.context.state, "suspended", "the older copy goes silent when a newer one opens");
  assert.equal(newer.context.state, "running");
  older.context.resume();
  assert.equal(older.context.state, "suspended");
  older.tap();
  assert.equal(older.context.state, "running");
  assert.equal(newer.context.state, "suspended");
});

test("without BroadcastChannel hiding and showing still work", () => {
  const a = page(undefined);
  a.tap();
  a.setHidden(true);
  assert.equal(a.context.state, "suspended");
  a.setHidden(false);
  assert.equal(a.context.state, "running");
});
