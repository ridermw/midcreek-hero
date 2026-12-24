(function (root) {
  "use strict";

  function isPhone({touch, coarse, width, height}) {
    return touch > 0 && coarse && Math.min(width, height) <= 600 && Math.max(width, height) <= 1000;
  }

  // Start on the control the game already focused, such as the saved hero.
  function menuStartId(controls) {
    return controls.find(item => item.focused && !item.disabled)?.id;
  }

  function menuStartTarget(twin) {
    return twin?.querySelector("input") ?? twin;
  }

  class TouchState {
    constructor(emit) {
      this.emit = emit;
      this.pointers = new Map();
    }
    press(id, action) {
      if (this.pointers.get(id) === action) return;
      this.release(id);
      const alreadyHeld = [...this.pointers.values()].includes(action);
      this.pointers.set(id, action);
      if (!alreadyHeld) this.emit(action, true);
    }
    release(id) {
      const action = this.pointers.get(id);
      if (!this.pointers.delete(id)) return;
      if (![...this.pointers.values()].includes(action)) this.emit(action, false);
    }
    clear() {
      for (const id of [...this.pointers.keys()]) this.release(id);
    }
  }

  function stickVector(dx, dy) {
    const distance = Math.hypot(dx, dy);
    const scale = Math.min(1, 28 / (distance || 1));
    const threshold = Math.max(9, distance * 0.4);
    return {x: dx * scale, y: dy * scale,
      horizontal: Math.abs(dx) < threshold ? "" : dx < 0 ? "move_left" : "move_right",
      vertical: Math.abs(dy) < threshold ? "" : dy < 0 ? "move_up" : "move_down"};
  }

  function relativeRect(rect, frame) {
    if (!rect || !frame || frame.width <= 0 || frame.height <= 0) return [];
    return [(rect.left - frame.left) / frame.width, (rect.top - frame.top) / frame.height,
      rect.width / frame.width, rect.height / frame.height];
  }

  // A and B never move or vanish. Only B's picture and state follow the prompt.
  function actionVisible(action) {
    return action === "jump" || action === "interact";
  }

  const ICONS = {
    jump: '<path d="M12 20V6M6 12l6-6 6 6"/>',
    hand: '<path d="M8 12V6.5a1.5 1.5 0 0 1 3 0V11m0-5.5a1.5 1.5 0 0 1 3 0V11m0-3a1.5 1.5 0 0 1 3 0v6c0 3-2 5-5 5h-1c-2 0-3-1-4-2.5L5 14.5a1.5 1.5 0 0 1 2.5-1.5L8 14"/>',
    wrench: '<path d="M14.5 6a4 4 0 0 0 4.7 5L9 21.2a2 2 0 0 1-3-3L16 8a4 4 0 0 0-1.5-2z"/>',
    magnifier: '<circle cx="10.5" cy="10.5" r="5.5"/><path d="M15 15l5.5 5.5"/>',
    switch: '<rect x="4" y="8" width="16" height="8" rx="4"/><circle cx="16" cy="12" r="2.2"/>',
    plug: '<path d="M9 3v5m6-5v5M6 8h12v3a6 6 0 0 1-12 0zM12 17v4"/>',
    door: '<path d="M6 21V4h10v17M4 21h16"/><circle cx="13.5" cy="12.5" r=".8"/>',
    dot: '<circle cx="12" cy="12" r="3"/>',
    slack: '<path d="M3 8c3 11 15 11 18 0"/><circle cx="3" cy="8" r="1.2"/><circle cx="21" cy="8" r="1.2"/>',
    reel: '<path d="M18.5 8A8 8 0 1 0 20 12"/><circle cx="12" cy="12" r="1.6"/><path d="M20 6v4h-4"/>',
    next: '<path d="M5 6l6 6-6 6M12 6l6 6-6 6"/>',
    down: '<path d="M6 5l6 6 6-6M6 12l6 6 6-6"/>',
    left: '<path d="M20 12H5M11 6l-6 6 6 6"/>',
    right: '<path d="M4 12h15M13 6l6 6-6 6"/>',
    up: '<path d="M6 19l6-6 6 6M6 12l6-6 6 6"/>',
    swap: '<path d="M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4"/>',
    stop: '<rect x="5" y="5" width="14" height="14" rx="2"/><rect x="9.5" y="9.5" width="5" height="5"/>',
    spray: '<rect x="8" y="3" width="8" height="5" rx="1"/><circle cx="12" cy="12" r="1.1"/><circle cx="8" cy="15.5" r="1.1"/><circle cx="16" cy="15.5" r="1.1"/><circle cx="12" cy="19.5" r="1.1"/><circle cx="5" cy="20" r="1.1"/><circle cx="19" cy="20" r="1.1"/>',
    turn: '<path d="M5 14a7 7 0 1 1 14 0v6"/><path d="M2.5 11.5L5 15l3.5-3.5"/>',
    wet: '<path d="M12 3c3 4.5 6 7.5 6 11a6 6 0 0 1-12 0c0-3.5 3-6.5 6-11z"/>',
    dry: '<rect x="4" y="6" width="16" height="12" rx="1.5"/><path d="M8.5 10.5h7M8.5 13.5h7"/>',
    pulse: '<path d="M2 15h6l3-10 3 14 2.5-4H22"/>',
    mark: '<path d="M7 21V3"/><path d="M7 3l12 5-12 5z"/>',
    tall: '<path d="M12 3v18M6.5 8.5L12 3l5.5 5.5M6.5 15.5L12 21l5.5-5.5"/>',
    wide: '<path d="M3 12h18M8.5 6.5L3 12l5.5 5.5M15.5 6.5L21 12l-5.5 5.5"/>',
  };

  function bModel(prompt) {
    const b = prompt?.b;
    return b ? {icon: ICONS[b.icon] ? b.icon : "dot", enabled: b.enabled !== false, hold: !!b.hold, ring: b.ring === "extra" ? "extra" : "", label: b.label || "Nothing to do"}
      : {icon: "dot", enabled: false, hold: false, ring: "", label: "Nothing to do"};
  }

  function aModel(prompt) {
    const a = prompt?.a;
    return a ? {icon: ICONS[a.icon] ? a.icon : "jump", enabled: a.enabled !== false, hold: !!a.hold, ring: a.ring === "extra" ? "extra" : "", label: a.label || "Jump"}
      : {icon: "jump", enabled: true, hold: false, ring: "", label: "Jump"};
  }

  function iconMarkup(icon) {
    return `<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">${ICONS[icon] ?? ICONS.dot}</svg>`;
  }

  function updateAButton(button, state, prompt) {
    const a = aModel(prompt);
    if (!a.hold) state.release("assist-jump");
    const aShape = `${a.icon}|${a.hold}|${a.enabled}|${a.ring}|${a.label}`;
    if (button.dataset.shape !== aShape) {
      button.dataset.shape = aShape;
      button.innerHTML = iconMarkup(a.icon);
      button.classList.toggle("is-idle", !a.enabled);
      button.classList.toggle("is-hold", a.hold);
      button.classList.toggle("ring-extra", a.ring === "extra");
      button.setAttribute("aria-label", a.label);
    }
    button.classList.toggle("is-glow", !!prompt?.glow && a.enabled);
  }

  function renderPrompt(text, graphic, buttons, model = {}, carry = "", reducedMotion = false, compact = false, announcement = null, standaloneTouch = false, held = "") {
    const steering = compact && model.display === "touch" && model.action?.startsWith("move_");
    const hold = !steering && model.action && model.intent === "hold";
    const hint = model.quiet ? "" : model.approach ? "Approach the work site" : hold ? "Hold" : "";
    const description = [model.description, carry, held].filter(Boolean).join(" | ");
    const visibleText = compact
      ? [hint, model.status, carry].filter(Boolean).join(" | ")
      : description;
    if (text.textContent !== visibleText) text.textContent = visibleText;
    if (announcement) {
      if (announcement.textContent !== description) announcement.textContent = description;
    } else if (text.getAttribute("aria-label") !== description) text.setAttribute("aria-label", description);
    const glyph = model.graphic;
    graphic.hidden = !!model.quiet || !model.action || !glyph || (model.display === "touch" && !standaloneTouch);
    if (!graphic.hidden) {
      graphic.textContent = glyph.label;
      graphic.dataset.shape = glyph.shape;
    }
    graphic.classList.toggle("guidance-pulse", !graphic.hidden && !!model.pulse && !model.held && !reducedMotion);
    for (const button of buttons) {
      const current = model.display === "touch" && button.dataset.action === model.action;
      button.classList.toggle("guidance-cue", current);
      button.classList.toggle("guidance-pulse", current && !!model.pulse && !model.held && !reducedMotion);
    }
  }

  // Only the copy the player is using makes sound, and none while the page is hidden.
  function installAudioGuard(win, doc) {
    const contexts = [];
    const silenced = new Set();
    const id = Math.random().toString(36).slice(2);
    let channel = null;
    let claimed = 0;
    let observed = 0;
    let superseded = false;
    let padWatch = null;
    let leaving = false;
    const hidden = () => leaving || doc.hidden === true || doc.visibilityState === "hidden";
    const blocked = () => hidden() || superseded;
    const quiet = promise => promise?.catch?.(() => {});
    function silence(context) {
      if (context.state !== "running" && context.state !== "interrupted") return;
      silenced.add(context);
      quiet(context.suspend());
    }
    function apply() {
      for (const context of contexts) {
        if (blocked()) silence(context);
        else if (silenced.delete(context) || context.state === "interrupted") quiet(context.resume());
      }
    }
    function post() {
      try { channel?.postMessage({id, at: claimed}); } catch (error) { channel = null; }
    }
    function listen() {
      if (channel || typeof win.BroadcastChannel !== "function") return;
      try {
        channel = new win.BroadcastChannel("midcreek-hero-audio");
        channel.onmessage = event => {
          const other = event.data;
          if (!other || other.id === id || typeof other.at !== "number") return;
          observed = Math.max(observed, other.at);
          if (other.at > claimed || (other.at === claimed && other.id > id)) {
            superseded = true;
            watchPads();
            apply();
          } else if (!superseded && claimed > 0) {
            // The newcomer missed this copy's claim, so repeat it.
            post();
          }
        };
      } catch (error) {
        channel = null;
      }
    }
    function claim() {
      listen();
      claimed = Math.max(Date.now(), claimed + 1, observed + 1);
      superseded = false;
      if (padWatch !== null) win.clearInterval(padWatch);
      padWatch = null;
      post();
      apply();
    }
    // Controller buttons raise no page event, so look for them while this copy is silent.
    function watchPads() {
      if (padWatch !== null || typeof win.setInterval !== "function") return;
      padWatch = win.setInterval(() => {
        const pads = win.navigator?.getGamepads?.() ?? [];
        if ([...pads].some(pad => pad && [...pad.buttons].some(button => button.pressed))) gesture();
      }, 250);
    }
    function gesture() {
      if (superseded) claim();
      if (blocked()) return;
      for (const context of contexts) {
        if (context.state !== "running" && context.state !== "closed") quiet(context.resume());
      }
    }
    function register(context) {
      const resume = context.resume.bind(context);
      context.resume = () => (blocked() ? Promise.resolve() : resume());
      context.addEventListener?.("statechange", () => {
        if (blocked() && context.state === "running") silence(context);
      });
      contexts.push(context);
      if (blocked()) silence(context);
    }
    for (const name of ["AudioContext", "webkitAudioContext"]) {
      const Base = win[name];
      if (typeof Base === "function") {
        win[name] = class extends Base {
          constructor(...args) {
            super(...args);
            register(this);
          }
        };
      }
    }
    doc.addEventListener("visibilitychange", () => {
      if (!hidden()) leaving = false;
      if (!hidden() && claimed === 0) claim();
      else apply();
    });
    for (const name of ["pagehide", "freeze"]) {
      win.addEventListener(name, () => {
        leaving = true;
        apply();
      });
    }
    win.addEventListener("pageshow", event => {
      leaving = false;
      if (event.persisted || (claimed === 0 && !hidden())) claim();
      else apply();
    });
    for (const name of ["pointerdown", "keydown", "touchend", "click"]) doc.addEventListener(name, gesture, true);
    listen();
    if (!hidden()) claim();
    return {contexts, blocked};
  }

  if (typeof module !== "undefined") module.exports = {installAudioGuard, isPhone, TouchState, stickVector, relativeRect, actionVisible, aModel, bModel, iconMarkup, updateAButton, renderPrompt, menuStartId, menuStartTarget};
  if (!root.document) return;
  installAudioGuard(root, root.document);
  const enabled = isPhone({
    touch: navigator.maxTouchPoints,
    coarse: matchMedia("(pointer: coarse)").matches,
    width: screen.width,
    height: screen.height,
  });
  let callback;
  let model;
  let shell;
  let menu;
  let controls;
  let prompt;
  let promptGraphic;
  let promptText;
  let promptAnnouncement;
  let status;
  let statusTime;
  let statusHealth;
  let statusWarning;
  let statusExplanation;
  let statusPause;
  let taskList;
  let rotate;
  let notice, noticeText;
  let zoomNotice, zoomText;
  let zoomTimer, zoomRecoveryTimer;
  let pause;
  let skipTraining;
  const twins = new Map();
  let revision = -1;
  let lastPortrait;
  let lastOrientation;
  let clearing = false;
  const contexts = [];
  const VIEWPORT = "width=device-width, initial-scale=1, viewport-fit=cover";
  let stick;
  let stickRing;
  const activeContacts = new Map();
  const contactElements = new Map();
  let stickZone;
  const state = new TouchState((action, down) => {
    if (!clearing) send({type: "action", action, down});
    shell?.querySelector(`[data-action="${action}"]`)?.setAttribute("aria-pressed", String(down));
  });

  // Godot owns its audio context. Resume it in the original browser gesture.
  if (enabled) {
    for (const name of ["AudioContext", "webkitAudioContext"]) {
      const Constructor = root[name];
      if (Constructor) root[name] = class extends Constructor {
        constructor(...args) {
          super(...args);
          contexts.push(this);
        }
      };
    }
  }

  function send(command) {
    if (callback) callback(JSON.stringify(command));
  }
  function resumeAudio() {
    for (const context of contexts) {
      if (context.state === "suspended") context.resume().catch(reportError);
    }
  }
  function releaseAll() {
    activeContacts.clear();
    contactElements.clear();
    stick = null;
    if (stickRing) stickRing.hidden = true;
    clearing = true;
    state.clear();
    clearing = false;
    send({type: "clear"});
  }
  function endStick() {
    stick = null;
    if (stickRing) stickRing.hidden = true;
    state.release("stick-x");
    state.release("stick-y");
  }
  function endContact(id) {
    activeContacts.delete(id);
    contactElements.delete(id);
    state.release(id);
  }
  // Some phone browsers never report a lifted finger. Touches keep the element they began on,
  // so anything held by an element that no remaining touch began on has been let go.
  function dropLiftedTouches(event) {
    const touches = [...(event.touches ?? [])];
    const held = element => touches.some(touch => touch.target === element || element.contains?.(touch.target));
    if (stick?.pointerType === "touch" && stickZone && !held(stickZone)) endStick();
    for (const [id, element] of [...contactElements]) {
      if (!held(element)) endContact(id);
    }
  }
  const TAP_CLICK_MS = 700;
  // Chromium sends no click for a tap made while another finger is down, so a touch tap acts on
  // pointerup. The click that follows that touch is ignored. Safari labels it "mouse", or gives it no
  // type, so match it by timing. A real mouse press comes with its own pointerdown, and keyboard
  // clicks have detail 0, so both still act.
  function onTap(node, act, nativeClick = false) {
    const downs = new Set();
    let tappedAt = -Infinity;
    node.addEventListener("pointerdown", event => {
      tappedAt = -Infinity;
      if (event.pointerType === "touch") downs.add(event.pointerId);
    });
    node.addEventListener("pointercancel", event => downs.delete(event.pointerId));
    node.addEventListener("pointerup", event => {
      if (!downs.delete(event.pointerId) || event.pointerType !== "touch") return;
      const box = node.getBoundingClientRect();
      if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) return;
      tappedAt = Date.now();
      act(event);
    });
    node.addEventListener("click", event => {
      if (event.detail !== 0 && Date.now() - tappedAt < TAP_CLICK_MS) {
        tappedAt = -Infinity;
        event.preventDefault();
        return;
      }
      if (!nativeClick) act(event);
    });
  }
  function suspend() {
    releaseAll();
    send({type: "suspend"});
  }
  function reportError(error) {
    console.error(error);
    if (notice) {
      noticeText.textContent = String(error);
      notice.hidden = false;
    }
  }
  function inPlay() {
    return document.body.classList.contains("mobile-playing");
  }
  function isZoomed() {
    return (root.visualViewport?.scale ?? 1) > 1.01;
  }
  // Safari can zoom from touches that touch-action covers, so also refuse the touch itself.
  function refuseZoom(event) {
    if (!inPlay() || !zoomNotice.hidden || !event.cancelable) return;
    // One finger must still click Pause, Move and Full screen, and scroll the task list.
    const single = event.type === "touchstart" && event.touches.length === 1;
    if (single && event.target.closest("button:not([data-action]), #mobile-tasks, #mobile-error")) return;
    event.preventDefault();
  }
  function setViewport(limits = "") {
    const meta = document.querySelector('meta[name="viewport"]');
    if (meta.content !== VIEWPORT + limits) meta.content = VIEWPORT + limits;
  }
  function resetZoom() {
    clearTimeout(zoomRecoveryTimer);
    zoomRecoveryTimer = null;
    clearTimeout(zoomTimer);
    zoomTimer = null;
    // The timer may have been waiting to lift the limits from an earlier reset.
    if (!isZoomed()) return setViewport();
    setViewport(", minimum-scale=1, maximum-scale=1");
    zoomTimer = setTimeout(() => {
      zoomTimer = null;
      setViewport();
      if (!isZoomed()) return;
      // Safari may ignore the limit. Let the player pinch back instead of rotating the phone.
      if (inPlay()) suspend();
      zoomNotice.hidden = false;
      placeZoomNotice();
    }, 1000);
  }
  function placeZoomNotice() {
    if (!isZoomed()) zoomNotice.hidden = true;
    if (zoomNotice.hidden) return;
    const {scale, offsetLeft, offsetTop, width, height} = root.visualViewport;
    Object.assign(zoomText.style, {left: `${offsetLeft}px`, top: `${offsetTop}px`,
      width: `${width}px`, height: `${height}px`, fontSize: `${20 / scale}px`});
  }
  function zoomChanged() {
    placeZoomNotice();
    if (!inPlay() || !isZoomed() || !zoomNotice.hidden) return;
    clearTimeout(zoomRecoveryTimer);
    zoomRecoveryTimer = setTimeout(() => {
      zoomRecoveryTimer = null;
      if (inPlay()) resetZoom();
    }, 200);
  }
  function element(tag, text, parent) {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    parent?.append(node);
    return node;
  }
  function layout() {
    if (!shell) return;
    const portrait = innerHeight > innerWidth;
    const orientation = screen.orientation?.angle ?? root.orientation ?? 0;
    if (portrait !== lastPortrait || orientation !== lastOrientation) {
      releaseAll();
      lastPortrait = portrait;
      lastOrientation = orientation;
    }
    shell.classList.toggle("portrait", portrait);
    if (model) visibility();
    if (portrait && model?.screen === "level" && !model.paused) suspend();
  }
  // Menus are drawn by the game. The HTML twins are invisible and only serve screen readers.
  function visibility() {
    const portrait = innerHeight > innerWidth;
    const playing = model.screen === "level" && !model.paused;
    const wasPlaying = inPlay();
    document.body.classList.toggle("mobile-playing", playing);
    if (wasPlaying && !playing) {
      releaseAll();
      clearTimeout(zoomRecoveryTimer);
      zoomRecoveryTimer = null;
      clearTimeout(zoomTimer);
      zoomTimer = null;
      setViewport();
    }
    controls.hidden = !playing;
    pause.hidden = !playing;
    status.hidden = !playing || portrait;
    menu.hidden = playing || portrait;
    rotate.hidden = !portrait;
    const message = "Rotate your phone to landscape to play." + (model.screen === "level" ? " The game is paused." : "");
    if (rotate.textContent !== message) rotate.textContent = message;
    return {portrait, playing};
  }
  function placeTwins() {
    for (const item of model.controls) {
      const twin = twins.get(item.id);
      if (!twin || !item.rect) continue;
      const key = item.rect.join(",");
      if (twin.dataset.rect !== key) {
        twin.dataset.rect = key;
        const [x, y, width, height] = item.rect.map(n => `${n * 100}%`);
        Object.assign(twin.style, {left: x, top: y, width, height});
      }
      const slider = twin.querySelector("input");
      if (slider && Number(slider.value) !== item.value) slider.value = item.value;
      const focused = String(!!item.focused);
      if (twin.dataset.gameFocused !== focused) twin.dataset.gameFocused = focused;
    }
  }
  function buildJoystick(parent) {
    const zone = element("div", "", parent);
    zone.className = "stick-zone";
    zone.setAttribute("aria-hidden", "true");
    stickRing = element("div", "", zone);
    stickRing.className = "stick-ring";
    stickRing.hidden = true;
    const knob = element("div", "", stickRing);
    knob.className = "stick-knob";
    stickZone = zone;
    zone.addEventListener("pointerdown", event => {
      if (event.button !== 0) return;
      if (stick) endStick();
      event.preventDefault();
      resumeAudio();
      zone.setPointerCapture(event.pointerId);
      stick = {id: event.pointerId, x: event.clientX, y: event.clientY, pointerType: event.pointerType};
      const rect = zone.getBoundingClientRect();
      stickRing.style.left = `${stick.x - rect.left}px`;
      stickRing.style.top = `${stick.y - rect.top}px`;
      knob.style.transform = "";
      stickRing.hidden = false;
    });
    zone.addEventListener("pointermove", event => {
      if (stick?.id !== event.pointerId) return;
      const v = stickVector(event.clientX - stick.x, event.clientY - stick.y);
      knob.style.transform = `translate(${v.x}px, ${v.y}px)`;
      if (v.horizontal) state.press("stick-x", v.horizontal); else state.release("stick-x");
      if (v.vertical) state.press("stick-y", v.vertical); else state.release("stick-y");
    });
    for (const name of ["pointerup", "pointercancel", "lostpointercapture"]) {
      zone.addEventListener(name, event => {
        if (stick?.id === event.pointerId) endStick();
      });
    }
    // No Move button is drawn. Screen readers still reach these four movement buttons.
    const movement = element("div", "", parent);
    movement.className = "movement-alternatives visually-hidden";
    movement.setAttribute("role", "group");
    movement.setAttribute("aria-label", "Movement");
    const alternatives = movement;
    for (const label of ["Left", "Right", "Up", "Down"]) actionButton("move_" + label.toLowerCase(), label, alternatives);
  }
  function actionButton(action, text, parent) {
    const button = element("button", text, parent);
    button.type = "button";
    button.dataset.action = action;
    button.setAttribute("aria-label", text);
    button.setAttribute("aria-pressed", "false");
    button.addEventListener("pointerdown", event => {
      if (event.pointerType === "mouse" && event.button !== 0) return;
      event.preventDefault();
      resumeAudio();
      button.setPointerCapture(event.pointerId);
      activeContacts.set(event.pointerId, action);
      if (event.pointerType === "touch") contactElements.set(event.pointerId, button);
      state.press(event.pointerId, action);
    });
    for (const eventName of ["pointerup", "pointercancel", "lostpointercapture"]) {
      button.addEventListener(eventName, event => {
        endContact(event.pointerId);
      });
    }
    button.addEventListener("pointermove", event => {
      if (!activeContacts.has(event.pointerId)) return;
      const target = document.elementFromPoint(event.clientX, event.clientY);
      if (target === button) state.press(event.pointerId, action);
      else state.release(event.pointerId);
    });
    // Screen readers activate buttons with click rather than pointer events.
    button.addEventListener("click", event => {
      if (event.detail !== 0 || button.hidden) return;
      resumeAudio();
      const heldWork = action === "interact"
        ? (model?.prompt?.intent === "hold" || model?.prompt?.b?.hold)
        : action === "jump" && model?.prompt?.a?.hold;
      if (action.startsWith("move_") || heldWork) {
        const id = `assist-${action}`;
        if (state.pointers.has(id)) state.release(id);
        else state.press(id, action);
      } else {
        send({type: "action", action, down: true});
        send({type: "action", action, down: false});
      }
    });
    return button;
  }
  function updateActions(prompt) {
    const b = bModel(prompt);
    const jump = controls.querySelector('.action-pad [data-action="jump"]');
    if (jump) updateAButton(jump, state, prompt);
    const button = controls.querySelector('.action-pad [data-action="interact"]');
    if (!button) return;
    button.classList.toggle("is-glow", !!prompt?.glow && b.enabled);
    const shape = `${b.icon}|${b.hold}|${b.enabled}|${b.ring}|${b.label}`;
    if (button.dataset.shape === shape) return;
    if (button.dataset.icon !== b.icon) {
      // A new target never inherits the finger that was on the old one.
      for (const [id, original] of activeContacts) {
        if (original !== "interact") continue;
        activeContacts.delete(id);
        state.release(id);
      }
      state.release("assist-interact");
    }
    button.dataset.shape = shape;
    button.dataset.icon = b.icon;
    button.innerHTML = iconMarkup(b.icon);
    button.classList.toggle("is-hold", b.hold);
    button.classList.toggle("ring-extra", b.ring === "extra");
    button.classList.toggle("is-idle", !b.enabled);
    button.setAttribute("aria-label", b.label);
  }
  function build() {
    document.body.classList.add("mobile");
    setViewport();
    shell = element("main", "", document.body);
    shell.id = "mobile-shell";
    menu = element("section", "", shell);
    menu.id = "mobile-menu";
    controls = element("section", "", shell);
    controls.id = "mobile-controls";
    controls.setAttribute("aria-label", "Game controls");
    buildJoystick(controls);
    const actions = element("div", "", controls);
    actions.className = "action-pad";
    for (const [action, label] of [["jump", "Jump"], ["interact", "Nothing to do"]]) {
      const button = actionButton(action, "", actions);
      button.setAttribute("aria-label", label);
      button.innerHTML = iconMarkup(action === "jump" ? "jump" : "dot");
      button.classList.add(action === "jump" ? "button-a" : "button-b");
      if (action === "interact") button.classList.add("is-idle");
    }
    const toolbar = element("div", "", shell);
    toolbar.className = "play-tools";
    if (document.fullscreenEnabled) {
      const fullscreen = element("button", "Full screen", toolbar);
      fullscreen.id = "mobile-fullscreen";
      onTap(fullscreen, async () => {
        try {
          if (document.fullscreenElement) await document.exitFullscreen();
          else await document.documentElement.requestFullscreen();
        } catch (error) {
          reportError(error);
        }
      });
      document.addEventListener("fullscreenchange", () => {
        fullscreen.textContent = document.fullscreenElement ? "Exit full screen" : "Full screen";
      });
    }
    skipTraining = element("button", "Skip", toolbar);
    skipTraining.id = "mobile-skip-training";
    skipTraining.hidden = true;
    onTap(skipTraining, () => {
      releaseAll();
      send({type: "leave_training"});
    });
    pause = element("button", "Pause", toolbar);
    pause.id = "mobile-pause";
    onTap(pause, () => {
      resumeAudio();
      releaseAll();
      send({type: "pause"});
    });
    status = element("div", "", shell);
    status.id = "mobile-status";
    status.className = "mobile-status";
    status.hidden = true;
    status.setAttribute("role", "group");
    statusTime = element("span", "", status);
    statusTime.className = "mobile-status-time";
    statusHealth = element("span", "", status);
    statusHealth.className = "mobile-status-health";
    statusHealth.setAttribute("aria-hidden", "true");
    for (let index = 0; index < 5; index += 1) {
      element("i", "", statusHealth);
    }
    statusWarning = element("span", "", status);
    statusWarning.className = "mobile-status-warning";
    statusPause = element("span", "", status);
    statusPause.className = "mobile-status-pause";
    statusPause.setAttribute("aria-hidden", "true");
    statusPause.hidden = true;
    element("i", "", statusPause);
    element("i", "", statusPause);
    statusExplanation = element("span", "", status);
    statusExplanation.className = "mobile-status-explanation";
    const tasks = element("details", "", controls);
    tasks.id = "mobile-tasks";
    const summary = element("summary", "", tasks);
    onTap(summary, () => { tasks.open = !tasks.open; }, true);
    element("span", "Tasks", summary);
    taskList = element("div", "", tasks);
    prompt = element("div", "", controls);
    prompt.id = "mobile-prompt";
    promptGraphic = element("span", "", prompt);
    promptGraphic.className = "control-graphic";
    promptGraphic.setAttribute("aria-hidden", "true");
    promptText = element("span", "", prompt);
    promptText.className = "hint-visible";
    promptText.setAttribute("aria-hidden", "true");
    promptAnnouncement = element("span", "", prompt);
    promptAnnouncement.className = "visually-hidden";
    promptAnnouncement.setAttribute("role", "status");
    promptAnnouncement.setAttribute("aria-atomic", "true");
    rotate = element("p", "Rotate your phone to landscape to play.", shell);
    rotate.id = "mobile-rotate";
    zoomNotice = element("div", "", shell);
    zoomNotice.id = "mobile-zoomed";
    zoomNotice.hidden = true;
    zoomText = element("p", "The view is zoomed in. Pinch two fingers together to fit the screen.", zoomNotice);
    zoomText.setAttribute("role", "alert");
    notice = element("div", "", shell);
    notice.id = "mobile-error";
    notice.hidden = true;
    noticeText = element("p", "", notice);
    noticeText.setAttribute("role", "alert");
    // The banner covers in-game menu buttons, so players need a way to clear it.
    element("button", "Dismiss", notice).addEventListener("click", () => {
      notice.hidden = true;
      resetZoom();
    });
    for (const name of ["touchstart", "gesturestart", "gesturechange"]) {
      document.addEventListener(name, refuseZoom, {capture: true, passive: false});
    }
    for (const name of ["touchend", "touchcancel"]) document.addEventListener(name, dropLiftedTouches, true);
    // The stick zone swallows taps on empty screen, so any touch tells the game to skip a wipe.
    document.addEventListener("pointerdown", event => {
      if (event.pointerType === "touch" && inPlay()) send({type: "skip"});
    }, true);
    shell.addEventListener("contextmenu", event => event.preventDefault());
    // Menu taps reach the game canvas directly, so audio resumes on any gesture.
    for (const name of ["pointerdown", "pointerup", "touchend"]) document.addEventListener(name, resumeAudio, true);
    addEventListener("blur", suspend);
    document.addEventListener("visibilitychange", () => { if (document.hidden) suspend(); });
    addEventListener("pagehide", suspend);
    addEventListener("resize", layout);
    screen.orientation?.addEventListener("change", layout);
    addEventListener("orientationchange", layout);
    root.visualViewport?.addEventListener("resize", layout);
    root.visualViewport?.addEventListener("resize", zoomChanged);
    root.visualViewport?.addEventListener("scroll", placeZoomNotice);
    layout();
  }
  function buildHelp(help, parent) {
    element("h2", `${help.title} · ${help.page} / ${help.count}`, parent);
    for (const control of help.controls) element("p", control.description, parent);
    element("p", help.instructions, parent);
  }
  function render(json) {
    model = JSON.parse(json);
    if (model.help?.instructions_rect) menu.dataset.helpInstructionsRect = JSON.stringify(model.help.instructions_rect);
    const {portrait, playing} = visibility();
    if (playing && portrait) {
      suspend();
      return;
    }
    const paused = !!model.prompt?.paused;
    const statusText = (paused ? "Paused. " : "") + (model.status || "");
    status.setAttribute("aria-label", statusText);
    statusPause.hidden = !paused;
    const timeText = model.time || "";
    if (statusTime.textContent !== timeText) statusTime.textContent = timeText;
    const health = Math.max(0, Math.min(5, Number(model.health || 0)));
    [...statusHealth.children].forEach((segment, index) => {
      segment.classList.toggle("full", index < health);
    });
    statusHealth.hidden = !!model.explore;
    const warningText = model.warning ? "TIME LOW" : "";
    if (statusWarning.textContent !== warningText) statusWarning.textContent = warningText;
    statusWarning.hidden = !warningText;
    status.classList.toggle("low", !!model.warning);
    const explanation = model.explanation || "";
    if (statusExplanation.textContent !== explanation) statusExplanation.textContent = explanation;
    statusExplanation.hidden = !model.explore;
    const training = playing && !!model.training;
    skipTraining.hidden = !training;
    taskList.parentElement.hidden = training;
    const tasks = model.tasks || "";
    if (taskList.textContent !== tasks) taskList.textContent = tasks;
    if (playing) updateActions(model.prompt);
    renderPrompt(promptText, promptGraphic, controls.querySelectorAll("[data-action]"),
      playing ? model.prompt : {}, playing ? model.carry : "",
      matchMedia("(prefers-reduced-motion: reduce)").matches, true, promptAnnouncement, false,
      playing ? model.held : "");
    if (revision !== model.revision) rebuildTwins();
    placeTwins();
  }
  function rebuildTwins() {
    revision = model.revision;
    taskList.parentElement.open = false;
    releaseAll();
    if (inPlay()) resetZoom();
    notice.hidden = true;
    menu.replaceChildren();
    twins.clear();
    const text = element("div", "", menu);
    text.className = "visually-hidden";
    element("h1", model.screen === "help" ? "How to Play" : model.paused ? "Paused" : "Midcreek Hero", text);
    if (model.screen === "help") buildHelp(model.help, text);
    else {
      if (model.summary && model.summary !== "Paused") element("p", model.summary, text).className = "menu-summary";
      if (model.paused && model.tasks) element("p", model.tasks, text).className = "menu-summary";
    }
    for (const item of model.controls) {
      let twin;
      if (item.kind === "button") {
        twin = element("button", item.text, menu);
        twin.disabled = item.disabled;
        twin.addEventListener("click", () => {
          resumeAudio();
          send({type: "menu", revision: model.revision, id: item.id});
        });
      } else {
        twin = element("label", item.text, menu);
        const slider = element("input", "", twin);
        slider.type = "range";
        for (const key of ["min", "max", "step", "value"]) slider[key] = item[key];
        slider.addEventListener("input", () => {
          resumeAudio();
          send({type: "menu", revision: model.revision, id: item.id, value: Number(slider.value)});
        });
      }
      twin.addEventListener("focusin", () => send({type: "menu_focus", revision: model.revision, id: item.id}));
      twins.set(item.id, twin);
    }
    placeTwins();
    const start = menuStartId(model.controls);
    (menuStartTarget(twins.get(start)) ?? menu.querySelector("button:not(:disabled), input"))?.focus({preventScroll: true});
  }

  root.MidcreekTouch = {
    enabled,
    connectGame(handler) {
      callback = handler;
      if (enabled) build();
    },
    render,
    avoidBounds() {
      const canvas = document.getElementById("canvas")?.getBoundingClientRect();
      const nodes = [status, document.querySelector(".play-tools"), document.querySelector("#mobile-tasks summary")];
      const rects = [];
      for (const node of nodes) {
        if (!node || node.hidden || node.getClientRects().length === 0) continue;
        const normalized = relativeRect(node.getBoundingClientRect(), canvas);
        if (normalized.length) rects.push(normalized);
      }
      return JSON.stringify(rects);
    },
    releaseAll,
    reportError,
  };
})(typeof window === "undefined" ? globalThis : window);
