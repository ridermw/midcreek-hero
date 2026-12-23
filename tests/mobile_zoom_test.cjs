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
    querySelector: () => null,
    querySelectorAll: () => [],
  });
}

// Boots the real touch layer. `resettable` is false for a browser that ignores maximum-scale.
function boot({resettable = true} = {}) {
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
    body, hidden: false, fullscreenEnabled: false,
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
    node: id => nodes.find(node => node.id === id),
    show(paused) {
      window.MidcreekTouch.render(JSON.stringify({screen: "level", paused, revision: ++revision, controls: [], prompt: {}}));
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
