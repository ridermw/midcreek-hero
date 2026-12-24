const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const source = fs.readFileSync(path.join(__dirname, "../web/mobile.js"), "utf8");

function eventTarget(extra = {}) {
  const listeners = new Map();
  return Object.assign(extra, {
    addEventListener(name, handler, options) {
      listeners.set(name, [...(listeners.get(name) ?? []), {handler, options}]);
    },
    fire(name, event = {}) {
      for (const {handler} of listeners.get(name) ?? []) handler(event);
    },
    listeners,
  });
}

function domNode(tag) {
  const classes = new Set();
  return eventTarget({
    tag, id: "", hidden: false, textContent: "", style: {}, dataset: {}, attributes: {}, children: [], parentElement: null,
    classList: {
      add: name => classes.add(name),
      contains: name => classes.has(name),
      toggle: (name, on) => { on ? classes.add(name) : classes.delete(name); },
    },
    append(child) { this.children.push(child); child.parentElement = this; },
    replaceChildren() { this.children = []; },
    setAttribute(name, value) { this.attributes[name] = value; },
    getAttribute(name) { return this.attributes[name]; },
    setPointerCapture() {},
    getBoundingClientRect: () => ({left: 0, top: 0}),
    contains(node) { return node === this || this.children.some(child => child.contains(node)); },
    querySelector: () => null,
    querySelectorAll: () => [],
  });
}

// Boots the real touch layer. `resettable` is false for a browser that ignores maximum-scale.
function boot({resettable = true, fullscreen = false} = {}) {
  const nodes = [];
  const commands = [];
  const timers = new Map();
  let timerId = 0;
  const visualViewport = eventTarget({scale: 1, offsetLeft: 0, offsetTop: 0, width: 844, height: 390});
  let content = "";
  const meta = {
    get content() { return content; },
    set content(value) {
      content = value;
      if (resettable && /maximum-scale=1\b/.test(value)) visualViewport.scale = 1;
    },
  };
  const body = domNode("body");
  const document = eventTarget({
    body, hidden: false, fullscreenEnabled: fullscreen,
    createElement(tag) { const node = domNode(tag); nodes.push(node); return node; },
    querySelector: selector => selector.startsWith("meta") ? meta : null,
  });
  const window = eventTarget({
    document, visualViewport, innerWidth: 844, innerHeight: 390, screen: {width: 844, height: 390},
    navigator: {maxTouchPoints: 5}, matchMedia: () => ({matches: true}), console,
    setTimeout: handler => { const id = ++timerId; timers.set(id, handler); return id; },
    clearTimeout: id => timers.delete(id),
  });
  window.window = window;
  vm.runInNewContext(source, window);
  window.MidcreekTouch.connectGame(json => commands.push(JSON.parse(json)));
  let revision = 0;
  return {
    document, visualViewport, meta, commands,
    byClass: name => nodes.find(node => node.className === name),
    byAction: action => nodes.find(node => node.dataset.action === action),
    node: id => nodes.find(node => node.id === id),
    show(paused, extra = {}) {
      window.MidcreekTouch.render(JSON.stringify({screen: "level", paused, revision: ++revision, controls: [], prompt: {}, ...extra}));
    },
    settle() { while (timers.size) this.tick(); },
    tick() {
      const [id, handler] = timers.entries().next().value ?? [];
      if (id !== undefined) {
        timers.delete(id);
        handler();
      }
    },
    zoom(scale) { visualViewport.scale = scale; visualViewport.fire("resize"); },
    prevents(name, fingers, matches = "") {
      let prevented = false;
      document.fire(name, {
        type: name, cancelable: true, touches: Array(fingers).fill({}),
        target: {closest: selector => matches && selector.includes(matches) ? {} : null},
        preventDefault() { prevented = true; },
      });
      return prevented;
    },
  };
}

test("two thumbs cannot start a native zoom during play, wherever they land", () => {
  const page = boot();
  page.show(false);
  assert.equal(page.prevents("touchstart", 2), true, "Two thumbs on the game must not start a zoom.");
  assert.equal(page.prevents("touchstart", 2, "button:not([data-action])"), true, "Two thumbs on Pause must not start a zoom.");
  assert.equal(page.prevents("gesturestart", 2), true, "Safari's own pinch event is refused.");
  assert.equal(page.document.listeners.get("touchstart").some(({options}) => options?.passive === false), true,
    "A passive listener cannot refuse a zoom.");
});

test("one thumb keeps Pause taps and task scrolling, and menus keep native zoom", () => {
  const page = boot();
  page.show(false);
  assert.equal(page.prevents("touchstart", 1), true, "A fast double tap on the game must not zoom.");
  assert.equal(page.prevents("touchstart", 1, "button:not([data-action])"), false, "Pause still receives its click.");
  assert.equal(page.prevents("touchstart", 1, "#mobile-tasks"), false, "The task list still scrolls.");
  page.show(true);
  assert.equal(page.prevents("touchstart", 2), false);
  assert.equal(page.prevents("gesturestart", 2), false);
});

test("a view zoomed during play returns to full size and leaves zoom allowed afterwards", () => {
  const page = boot();
  page.show(false);
  page.settle();
  page.zoom(2.5);
  page.settle();
  assert.equal(page.visualViewport.scale, 1);
  assert.doesNotMatch(page.meta.content, /maximum-scale/);
  assert.equal(page.node("mobile-zoomed").hidden, true);
  assert.equal(page.commands.some(({type}) => type === "suspend"), false, "Recovery does not interrupt play.");
});

test("starting play resets a zoom left over from a menu", () => {
  const page = boot();
  page.show(true);
  page.settle();
  page.zoom(2);
  page.settle();
  assert.equal(page.visualViewport.scale, 2, "Zoom used for reading stays.");
  page.show(false);
  page.settle();
  assert.equal(page.visualViewport.scale, 1);
});

test("pausing right after a reset still leaves zoom allowed", () => {
  const page = boot();
  page.show(false);
  page.settle();
  page.zoom(2.5);
  page.tick();
  assert.equal(page.visualViewport.scale, 1, "The reset has happened, but its cleanup has not.");
  page.show(true);
  page.settle();
  assert.doesNotMatch(page.meta.content, /maximum-scale/);
});

test("pausing cancels a pending gameplay zoom reset", () => {
  const page = boot();
  page.show(false);
  page.settle();
  page.zoom(2.5);
  page.show(true);
  page.tick();
  assert.doesNotMatch(page.meta.content, /maximum-scale/);
  assert.equal(page.node("mobile-zoomed").hidden, true);
});

test("pausing during recovery cleans viewport limits without showing the gameplay notice", () => {
  const page = boot({resettable: false});
  page.show(false);
  page.settle();
  page.zoom(2.5);
  page.tick();
  assert.match(page.meta.content, /maximum-scale=1/);
  page.show(true);
  page.settle();
  assert.doesNotMatch(page.meta.content, /maximum-scale/);
  assert.equal(page.node("mobile-zoomed").hidden, true);
});

test("moving between menus keeps the zoom someone is reading with", () => {
  const page = boot();
  page.show(true);
  page.settle();
  page.zoom(2);
  page.show(true);
  page.settle();
  assert.equal(page.visualViewport.scale, 2);
});

test("a browser that refuses the reset pauses and offers a pinch back to full size", () => {
  const page = boot({resettable: false});
  page.show(false);
  page.settle();
  page.zoom(2.5);
  page.settle();
  const notice = page.node("mobile-zoomed");
  assert.equal(notice?.hidden, false, "The player is told how to restore the view.");
  assert.equal(page.commands.at(-1).type, "suspend");
  assert.equal(page.prevents("touchstart", 2), false, "The pinch that restores the view is allowed.");
  page.zoom(1);
  assert.equal(notice.hidden, true);
});

// Chromium does not lose lift events by itself, so these tests simply never send them.
function fingers() {
  const down = new Map();
  return {
    touch(page, id, node, x = 10, pointerType = "touch") {
      down.set(id, {target: node, pointerType});
      node.fire("pointerdown", {pointerId: id, pointerType, button: 0, clientX: x, clientY: 10, preventDefault() {}});
    },
    move(node, id, x, pointerType = "touch") {
      node.fire("pointermove", {pointerId: id, pointerType, clientX: x, clientY: 10});
    },
    // The browser reports the remaining touches but never sends pointerup for the lifted one.
    lose(page, id, type = "touchend") {
      down.delete(id);
      const touches = [...down.values()].filter(contact => contact.pointerType === "touch").map(({target}) => ({target}));
      page.document.fire(type, {type, touches});
    },
    lift(node, id) {
      down.delete(id);
      node.fire("pointerup", {pointerId: id, pointerType: "touch"});
    },
  };
}
const held = (page, action) => page.commands.filter(c => c.action === action).at(-1)?.down === true;

test("a missed lift of the move thumb releases movement while Jump stays held", () => {
  const page = boot();
  page.show(false);
  const zone = page.byClass("stick-zone");
  const jump = page.byAction("jump");
  const hand = fingers();
  hand.touch(page, 1, zone, 100);
  hand.move(zone, 1, 20);
  hand.touch(page, 2, jump);
  assert.equal(held(page, "move_left"), true);
  assert.equal(held(page, "jump"), true);
  hand.lose(page, 1);
  assert.equal(held(page, "move_left"), false, "Movement stops when its thumb is gone.");
  assert.equal(held(page, "jump"), true, "The other thumb is unaffected.");
  hand.touch(page, 3, zone, 100);
  hand.move(zone, 3, 180);
  assert.equal(held(page, "move_right"), true, "Touching the joystick again works.");
});

test("a missed lift of the Jump thumb releases Jump while movement stays held, and cancels count too", () => {
  const page = boot();
  page.show(false);
  const zone = page.byClass("stick-zone");
  const jump = page.byAction("jump");
  const hand = fingers();
  hand.touch(page, 1, zone, 100);
  hand.move(zone, 1, 20);
  hand.touch(page, 2, jump);
  hand.lose(page, 2, "touchcancel");
  assert.equal(held(page, "jump"), false);
  assert.equal(held(page, "move_left"), true);
  hand.lose(page, 1);
  assert.equal(held(page, "move_left"), false);
});

test("a new joystick touch replaces a stale one, and normal lifts still work in either order", () => {
  const page = boot();
  page.show(false);
  const zone = page.byClass("stick-zone");
  const jump = page.byAction("jump");
  const hand = fingers();
  hand.touch(page, 1, zone, 100);
  hand.move(zone, 1, 20);
  hand.touch(page, 4, zone, 100);
  hand.move(zone, 4, 180);
  assert.equal(held(page, "move_left"), false);
  assert.equal(held(page, "move_right"), true);
  hand.touch(page, 5, jump);
  hand.lift(jump, 5);
  assert.equal(held(page, "jump"), false);
  hand.lift(zone, 4);
  assert.equal(held(page, "move_right"), false);
});

test("touch lifts do not release mouse or pen controls", () => {
  for (const pointerType of ["mouse", "pen"]) {
    const page = boot();
    page.show(false);
    const zone = page.byClass("stick-zone");
    const jump = page.byAction("jump");
    const repair = page.byAction("interact");
    const hand = fingers();
    hand.touch(page, 1, zone, 100, pointerType);
    hand.move(zone, 1, 20, pointerType);
    hand.touch(page, 2, jump, 10, "pen");
    hand.touch(page, 3, repair);
    hand.lose(page, 3);
    assert.equal(held(page, "move_left"), true, `${pointerType} joystick remains held.`);
    assert.equal(held(page, "jump"), true, "Pen-held buttons remain held.");
    assert.equal(held(page, "interact"), false, "The lifted touch button is released.");
    hand.lift(zone, 1);
    hand.lift(jump, 2);
    assert.equal(held(page, "move_left"), false);
    assert.equal(held(page, "jump"), false);
  }
});

function tapper(page, node) {
  node.getBoundingClientRect = () => ({left: 0, top: 0, right: 50, bottom: 50});
  return {
    tap(id) {
      node.fire("pointerdown", {pointerId: id, pointerType: "touch", clientX: 10, clientY: 10});
      node.fire("pointerup", {pointerId: id, pointerType: "touch", clientX: 10, clientY: 10});
    },
    press({pointerId, pointerType}) {
      node.fire("pointerdown", {pointerId, pointerType, clientX: 10, clientY: 10});
      node.fire("pointerup", {pointerId, pointerType, clientX: 10, clientY: 10});
    },
    click({pointerId, pointerType, detail} = {}) {
      let defaultPrevented = false;
      node.fire("click", {pointerId, pointerType, detail, preventDefault() { defaultPrevented = true; }});
      return defaultPrevented;
    },
  };
}

test("Pause opens from a tap while another finger holds the stick, and its click does not pause twice", () => {
  const page = boot();
  page.show(false);
  const zone = page.byClass("stick-zone");
  const hand = fingers();
  hand.touch(page, 1, zone, 100);
  hand.move(zone, 1, 20);
  assert.equal(held(page, "move_left"), true);
  const pause = tapper(page, page.node("mobile-pause"));
  pause.tap(2);
  const pauses = () => page.commands.filter(c => c.type === "pause").length;
  assert.equal(pauses(), 1, "A second finger's tap pauses without waiting for a click.");
  assert.deepEqual(page.commands.slice(-2).map(c => c.type), ["clear", "pause"], "The held direction is released on pause.");
  assert.equal(pause.click({detail: 0}), false, "A keyboard click is not suppressed when a two-finger tap has no follow-up click.");
  assert.equal(pauses(), 2);
  pause.press({pointerType: "mouse", pointerId: 1});
  assert.equal(pause.click({pointerType: "mouse", pointerId: 1, detail: 1}), false, "A mouse press right after a tap still clicks.");
  assert.equal(pauses(), 3);
  pause.tap(3);
  assert.equal(pauses(), 4);
  assert.equal(pause.click({pointerType: "touch", pointerId: 3}), true, "The originating touch click is suppressed.");
  assert.equal(pauses(), 4);
});

test("Skip appears only in training, acts once per touch, and keeps keyboard clicks", () => {
  const page = boot();
  page.show(false);
  const node = page.node("mobile-skip-training");
  assert.equal(node.hidden, true, "A real level has no Skip.");
  page.show(false, {training: true});
  assert.equal(node.hidden, false, "Training shows Skip.");
  const skip = tapper(page, node);
  const leaves = () => page.commands.filter(c => c.type === "leave_training").length;
  skip.tap(1);
  assert.equal(leaves(), 1, "A touch leaves training at once.");
  // Safari follows a touch with a click labelled "mouse", or with no type at all.
  assert.equal(skip.click({pointerType: "mouse", detail: 1}), true, "The mouse-labelled click is ignored.");
  skip.tap(2);
  assert.equal(skip.click({detail: 1}), true, "A click with no type is ignored.");
  assert.equal(leaves(), 2, "Each touch leaves once.");
  assert.equal(skip.click({detail: 0}), false, "A keyboard click still works.");
  page.show(false, {training: true, paused: false});
  page.show(false);
  assert.equal(node.hidden, true, "Skip goes away when training ends.");
});

test("Tasks and Full screen respond to a tap while the stick is held, once per tap", async () => {
  const page = boot({fullscreen: true});
  page.document.documentElement = {requestFullscreen: () => { page.requested = (page.requested ?? 0) + 1; return Promise.resolve(); }};
  page.show(false);
  const details = page.node("mobile-tasks");
  const summary = details.children[0];
  const tasks = tapper(page, summary);
  tasks.tap(2);
  assert.equal(details.open, true, "A tap opens the task list.");
  assert.equal(tasks.click({pointerType: "touch", pointerId: 2}), true);
  assert.equal(details.open, true, "The native click after a tap does not toggle it again.");
  assert.equal(tasks.click({detail: 0}), false, "An immediate keyboard click remains available.");
  details.open = !details.open;
  assert.equal(details.open, false, "The native keyboard click closes the task list.");
  const full = tapper(page, page.node("mobile-fullscreen"));
  full.tap(3);
  assert.equal(full.click({pointerType: "touch", pointerId: 3}), true);
  assert.equal(page.requested, 1);
});

test("a touch that slides off Pause before lifting does not pause", () => {
  const page = boot();
  page.show(false);
  const node = page.node("mobile-pause");
  tapper(page, node);
  node.fire("pointerdown", {pointerId: 2, pointerType: "touch", clientX: 10, clientY: 10});
  node.fire("pointerup", {pointerId: 2, pointerType: "touch", clientX: 200, clientY: 10});
  assert.equal(page.commands.some(c => c.type === "pause"), false);
});

// Safari reports the click after a touch as pointer 1, type "mouse". Before 18.2 it had no pointer type.
for (const [name, click] of [["current Safari", {pointerType: "mouse", pointerId: 1, detail: 1}], ["older Safari", {detail: 1}]]) {
  test(`one tap on Pause, Tasks or Full screen acts once in ${name}`, () => {
    const page = boot({fullscreen: true});
    page.document.documentElement = {requestFullscreen: () => { page.requested = (page.requested ?? 0) + 1; return Promise.resolve(); }};
    page.show(false);
    const tasks = tapper(page, page.node("mobile-tasks").children[0]);
    for (const open of [true, false, true]) {
      tasks.tap(2);
      assert.equal(tasks.click(click), true, "The native click must not toggle the list back.");
      assert.equal(page.node("mobile-tasks").open, open, "Each tap toggles the task list once.");
    }
    const full = tapper(page, page.node("mobile-fullscreen"));
    full.tap(2);
    full.click(click);
    assert.equal(page.requested, 1);
    const pause = tapper(page, page.node("mobile-pause"));
    pause.tap(2);
    pause.click(click);
    assert.equal(page.commands.filter(c => c.type === "pause").length, 1, "One tap pauses once.");
  });
}
