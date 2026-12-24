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

function page(Channel, {hidden = false} = {}) {
  const doc = Object.assign(new Target(), {hidden, visibilityState: hidden ? "hidden" : "visible"});
  const timers = new Set();
  const pads = [];
  const win = Object.assign(new Target(), {
    BroadcastChannel: Channel,
    navigator: {getGamepads: () => pads},
    setInterval: fn => { timers.add(fn); return fn; },
    clearInterval: id => timers.delete(id),
  });
  class AudioContext extends Target {
    constructor() { super(); this.state = "suspended"; }
    resume() { this.state = "running"; return Promise.resolve(); }
    suspend() { this.state = "suspended"; return Promise.resolve(); }
  }
  win.AudioContext = AudioContext;
  installAudioGuard(win, doc);
  const context = new win.AudioContext();
  return {
    win, doc, context, pads,
    tick() { for (const fn of [...timers]) fn(); },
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

test("two pages claiming in the same millisecond settle on one winner", t => {
  t.mock.method(Date, "now", () => 5000);
  const ids = [0.9, 0.1];
  t.mock.method(Math, "random", () => ids.shift() ?? 0.5);
  const Channel = bus();
  const first = page(Channel);
  first.tap();
  const second = page(Channel);
  second.tap();
  const sounding = [first, second].filter(copy => copy.context.state === "running");
  assert.equal(sounding.length, 1, "exactly one copy keeps the sound");
});

test("a page opened in the background takes the sound when it is first shown", t => {
  let now = 1000;
  t.mock.method(Date, "now", () => ++now);
  const Channel = bus();
  const older = page(Channel);
  older.tap();
  const background = page(Channel, {hidden: true});
  assert.equal(older.context.state, "running", "a hidden newcomer does not silence the visible copy");
  background.setHidden(false);
  background.tap();
  assert.equal(background.context.state, "running");
  assert.equal(older.context.state, "suspended");
});

test("a click or a controller button brings the sound back to a silenced copy", t => {
  let now = 1000;
  t.mock.method(Date, "now", () => ++now);
  const Channel = bus();
  const older = page(Channel);
  older.tap();
  const newer = page(Channel);
  newer.tap();
  assert.equal(older.context.state, "suspended");
  older.doc.fire("click");
  assert.equal(older.context.state, "running");
  assert.equal(newer.context.state, "suspended");
  newer.tick();
  assert.equal(newer.context.state, "suspended", "an idle controller does nothing");
  newer.pads.push({buttons: [{pressed: false}, {pressed: true}]});
  newer.tick();
  assert.equal(newer.context.state, "running");
  assert.equal(older.context.state, "suspended");
});
