const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const file = path.join(__dirname, "../web/mobile.js");
const stylesheet = path.join(__dirname, "../web/mobile.css");

function cueNode(action = "") {
  const classes = new Set();
  let content = "";
  return {
    dataset: {action}, hidden: false, writes: 0, textWrites: 0,
    get textContent() { return content; },
    set textContent(value) { content = value; this.textWrites++; },
    attributes: {"aria-pressed": "true"},
    getAttribute(name) { return this.attributes[name]; },
    setAttribute(name, value) { this.attributes[name] = value; this.writes++; },
    classList: {toggle(name, value) { value ? classes.add(name) : classes.delete(name); }, contains(name) { return classes.has(name); }},
  };
}

test("live status text announces a changed purpose once even when the compact Hold text is unchanged", () => {
  const {renderPrompt} = require(file);
  const visible = cueNode(), graphic = cueNode(), announcement = cueNode();
  const model = {action: "repair", intent: "hold", display: "touch", status: "",
    description: "Hold Repair to repair", graphic: {shape: "touch", label: "Repair"}, pulse: true};
  renderPrompt(visible, graphic, [], model, "", false, true, announcement);
  assert.equal(announcement.textContent, "Hold Repair to repair", "The full description must be actual live-region text, not only aria-label.");
  const install = {...model, description: "Hold Repair to install the PSU"};
  renderPrompt(visible, graphic, [], install, "", false, true, announcement);
  assert.equal(visible.textContent, "Hold");
  assert.equal(announcement.textContent, "Hold Repair to install the PSU");
  const updates = announcement.textWrites;
  renderPrompt(visible, graphic, [], {...install, held: true, pulse: false}, "", false, true, announcement);
  renderPrompt(visible, graphic, [], install, "", false, true, announcement);
  assert.equal(announcement.textWrites, updates, "Held and pulse refreshes must not repeat the announcement.");
});

test("touch steering has no gameplay caption but retains announcements and carry status", () => {
  const {renderPrompt} = require(file);
  const visible = cueNode(), graphic = cueNode(), announcement = cueNode();
  const model = {action: "move_right", intent: "hold", display: "touch", description: "Drag right to run right"};
  renderPrompt(visible, graphic, [], model, "", false, true, announcement);
  assert.equal(visible.textContent, "");
  assert.equal(announcement.textContent, model.description);
  renderPrompt(visible, graphic, [], model, "Carrying PSU", false, true, announcement);
  assert.equal(visible.textContent, "Carrying PSU");
});

test("a level explained by pictures shows no hint words but still announces them", () => {
  const {renderPrompt} = require(file);
  const visible = cueNode(), graphic = cueNode(), announcement = cueNode();
  const model = {action: "repair", intent: "hold", display: "touch", quiet: true, status: "",
    description: "Hold Repair to install the PSU", graphic: {shape: "touch", label: "Repair"}};
  renderPrompt(visible, graphic, [], model, "", false, true, announcement);
  assert.equal(visible.textContent, "");
  assert.equal(announcement.textContent, "Hold Repair to install the PSU");
  renderPrompt(visible, graphic, [], {...model, approach: true}, "", false, true, announcement);
  assert.equal(visible.textContent, "");
});

test("held-item announcements stay live without adding text to the visible prompt", () => {
  const {renderPrompt} = require(file);
  const visible = cueNode(), graphic = cueNode(), announcement = cueNode();
  const model = {action: "repair", intent: "hold", display: "touch", description: "Hold Repair to install the PSU",
    graphic: {shape: "touch", label: "Repair"}};
  renderPrompt(visible, graphic, [], model, "", false, true, announcement, false, "Carrying PSU");
  assert.equal(visible.textContent, "Hold");
  assert.equal(announcement.textContent, "Hold Repair to install the PSU | Carrying PSU");
  renderPrompt(visible, graphic, [], model, "", false, true, announcement, false, "");
  assert.equal(visible.textContent, "Hold");
  assert.equal(announcement.textContent, "Hold Repair to install the PSU");
});

test("live hints show graphics, Hold and status only while retaining full semantic descriptions", () => {
  const {renderPrompt} = require(file);
  const text = cueNode(), graphic = cueNode();
  const press = {action: "jump", intent: "press", display: "keyboard", description: "Press Space to jump cables",
    graphic: {shape: "keycap", label: "Space"}};
  renderPrompt(text, graphic, [], press, "", false, true);
  assert.equal(graphic.textContent, "Space");
  assert.equal(text.textContent, "", "Live action prose must not duplicate the keycap.");
  assert.equal(text.attributes["aria-label"], "Press Space to jump cables");
  const hold = {action: "repair", intent: "hold", display: "touch", description: "Hold Repair to repair",
    status: "", graphic: {shape: "touch", label: "Repair"}};
  renderPrompt(text, graphic, [], hold, "", false, true);
  assert.equal(text.textContent, "Hold");
  renderPrompt(text, graphic, [], {...hold, description: "Hold Repair to install the PSU"}, "", false, true);
  assert.equal(text.textContent, "Hold");
  assert.equal(text.attributes["aria-label"], "Hold Repair to install the PSU", "A changed purpose must update accessibility even when visible Hold is unchanged.");
  renderPrompt(text, graphic, [], {action: "", status: "Wrong order. Start again at switch 1", description: "Wrong order. Start again at switch 1"}, "", false, true);
  assert.equal(text.textContent, "Wrong order. Start again at switch 1");
  renderPrompt(text, graphic, [], press);
  assert.equal(text.textContent, "Press Space to jump cables", "Help keeps its full purpose text.");
});

test("structured touch guidance highlights only the existing requested button without changing pressed state", () => {
  const {renderPrompt} = require(file);
  assert.equal(typeof renderPrompt, "function", "structured prompt renderer is missing");
  const text = cueNode(), graphic = cueNode(), repair = cueNode("repair"), jump = cueNode("jump");
  const nodes = [repair, jump];
  const model = {action: "repair", intent: "hold", display: "touch", description: "Hold Repair to repair", pulse: true, held: false, graphic: {shape: "touch", label: "Repair"}};
  renderPrompt(text, graphic, nodes, model);
  assert.equal(repair.classList.contains("guidance-cue"), true);
  assert.equal(repair.classList.contains("guidance-pulse"), true);
  assert.equal(jump.classList.contains("guidance-cue"), false);
  assert.equal(graphic.hidden, true, "touch uses the original button, not a duplicate");
  assert.equal(repair.attributes["aria-pressed"], "true");
  assert.equal(text.textContent, "Hold Repair to repair");
  const writes = text.writes;
  renderPrompt(text, graphic, nodes, {...model, held: true});
  assert.equal(text.writes, writes, "held-state changes must not repeat accessible announcements");
  assert.equal(repair.classList.contains("guidance-pulse"), false);
  renderPrompt(text, graphic, nodes, {...model, action: "jump", description: "Press Jump", graphic: {shape: "touch", label: "Jump"}}, "", true);
  assert.equal(repair.classList.contains("guidance-cue"), false);
  assert.equal(jump.classList.contains("guidance-cue"), true);
  assert.equal(jump.classList.contains("guidance-pulse"), false, "reduced motion uses a static highlight");
  assert.equal(nodes[0], repair, "existing controls retain their identities");
  assert.equal(nodes[1], jump);
  renderPrompt(text, graphic, nodes, {});
  assert.equal(jump.classList.contains("guidance-cue"), false);
  assert.equal(text.textContent, "");
  assert.equal(jump.attributes["aria-pressed"], "true", "clearing cues never releases held contacts");
});

test("phone prompt honors a chosen keyboard or gamepad graphic without guessing actions from prose", () => {
  const {renderPrompt} = require(file);
  assert.equal(typeof renderPrompt, "function");
  const text = cueNode(), graphic = cueNode(), repair = cueNode("repair");
  renderPrompt(text, graphic, [repair], {action: "repair", display: "gamepad", description: "Hold X to repair", graphic: {shape: "button", label: "X"}});
  assert.equal(graphic.hidden, false);
  assert.equal(graphic.textContent, "X");
  assert.equal(graphic.dataset.shape, "button");
  assert.equal(repair.classList.contains("guidance-cue"), false);
  renderPrompt(text, graphic, [repair], {action: "", display: "touch", description: "Bring the PSU. Repair later."});
  assert.equal(repair.classList.contains("guidance-cue"), false);
  assert.equal(text.textContent, "Bring the PSU. Repair later.");
});

test("phone controls require touch, coarse input and phone screen dimensions", () => {
  assert.ok(fs.existsSync(file), "Mobile browser interface is missing");
  const {isPhone} = require(file);
  assert.equal(isPhone({touch: 5, coarse: true, width: 390, height: 844}), true);
  assert.equal(isPhone({touch: 5, coarse: true, width: 844, height: 390}), true);
  assert.equal(isPhone({touch: 0, coarse: true, width: 390, height: 844}), false);
  assert.equal(isPhone({touch: 5, coarse: false, width: 390, height: 844}), false);
  assert.equal(isPhone({touch: 10, coarse: true, width: 1920, height: 1080}), false);
  assert.equal(isPhone({touch: 10, coarse: true, width: 1366, height: 768}), false);
});

test("phone status bounds are normalized to the game canvas", () => {
  const {relativeRect} = require(file);
  assert.deepEqual(relativeRect(
    {left: 10, top: 10, width: 824, height: 44},
    {left: 0, top: 0, width: 844, height: 390},
  ), [10 / 844, 10 / 390, 824 / 844, 44 / 390]);
  assert.deepEqual(relativeRect({left: 0, top: 0, width: 10, height: 10}, {left: 0, top: 0, width: 0, height: 390}), []);
});

test("phone gameplay status is visible in its own centered strip", () => {
  const script = fs.readFileSync(file, "utf8");
  const css = fs.readFileSync(stylesheet, "utf8");
  assert.match(script, /status = element\("div", "", shell\)/);
  assert.match(script, /status\.id = "mobile-status";\s*status\.className = "mobile-status";\s*status\.hidden = true;/);
  assert.match(script, /model\.health/);
  assert.match(script, /model\.time/);
  assert.match(script, /model\.warning/);
  assert.match(script, /status\.setAttribute\("role", "group"\)/);
  assert.match(script, /statusExplanation\.textContent/);
  assert.match(script, /statusExplanation\.hidden = !model\.explore/);
  assert.doesNotMatch(script, /status\.textContent = statusText/);
  assert.match(css, /#mobile-status\s*\{[^}]*position:\s*absolute; top:\s*var\(--edge\); left:\s*50%/s);
  assert.match(css, /\.mobile-status-time/);
  assert.match(css, /#mobile-status\.low \.mobile-status-time\s*\{\s*color:\s*#ff5a4d;/);
  assert.match(css, /\.mobile-status-health/);
  assert.match(css, /\.mobile-status-warning/);
  assert.match(css, /\.mobile-status-explanation/);
});

test("independent fingers and cancellation preserve other held actions", () => {
  assert.ok(fs.existsSync(file), "Mobile browser interface is missing");
  const {TouchState} = require(file);
  const events = [];
  const state = new TouchState((action, down) => events.push([action, down]));
  state.press(1, "move_right");
  state.press(2, "jump");
  state.press(3, "move_right");
  state.release(1);
  assert.deepEqual(events, [["move_right", true], ["jump", true]]);
  state.release(2);
  assert.deepEqual(events.at(-1), ["jump", false]);
  state.clear();
  assert.deepEqual(events.at(-1), ["move_right", false]);
  const count = events.length;
  state.release(3);
  state.clear();
  assert.equal(events.length, count);
});

test("joystick ignores a resting thumb, supports diagonals and clamps the knob on long drags", () => {
  const {stickVector} = require(file);
  for (const [dx, dy, horizontal, vertical] of [
    [3, -4, "", ""], [90, 3, "move_right", ""], [-22, -23, "move_left", "move_up"], [1, 90, "", "move_down"],
  ]) {
    const v = stickVector(dx, dy);
    assert.equal(v.horizontal, horizontal);
    assert.equal(v.vertical, vertical);
    assert.ok(Math.hypot(v.x, v.y) <= 28.001);
  }
});

test("dragging a finger between pad directions releases the previous action", () => {
  assert.ok(fs.existsSync(file), "Mobile browser interface is missing");
  const {TouchState} = require(file);
  const events = [];
  const state = new TouchState((action, down) => events.push([action, down]));
  state.press(1, "move_left");
  state.press(1, "move_up");
  state.release(1);
  assert.deepEqual(events, [["move_left", true], ["move_left", false], ["move_up", true], ["move_up", false]]);
});

test("A and B always stay put and B follows what is nearby", () => {
  const {actionVisible, aModel, bModel, iconMarkup} = require(file);
  assert.equal(actionVisible("slide"), false, "There is no Slide button.");
  for (const action of ["repair", "diagnose", "move"]) assert.equal(actionVisible(action), false, `No ${action} button.`);
  assert.equal(actionVisible("jump"), true);
  assert.equal(actionVisible("interact"), true);
  assert.deepEqual(bModel({b: {icon: "wrench", enabled: true, hold: true, label: "Repair, hold"}}),
    {icon: "wrench", enabled: true, hold: true, ring: "", label: "Repair, hold"});
  assert.equal(bModel({b: {icon: "next", enabled: true, ring: "extra"}}).ring, "extra", "The mini-game ring shows on B.");
  assert.deepEqual(bModel(null), {icon: "dot", enabled: false, hold: false, ring: "", label: "Nothing to do"});
  assert.equal(bModel({b: {icon: "left", enabled: true}}).icon, "left", "Balance the load shows a left arrow on B.");
  for (const icon of ["left", "right"]) assert.notEqual(iconMarkup(icon), iconMarkup("dot"), `The ${icon} arrow has its own picture.`);
  for (const icon of ["up", "down", "swap", "stop"]) assert.notEqual(iconMarkup(icon), iconMarkup("dot"), `The ${icon} picture is drawn for the cooling and leak games.`);
  for (const icon of ["spray", "turn"]) assert.notEqual(iconMarkup(icon), iconMarkup("dot"), `The ${icon} picture is drawn for the fire game.`);
  assert.equal(bModel({b: {icon: "spray", enabled: true, hold: true}}).hold, true, "Sweep the flames shows B as a held spray button.");
  assert.equal(aModel({a: {icon: "up", enabled: true, hold: true}}).hold, true, "Hold the pressure shows A as a held button.");
  assert.equal(aModel({a: {icon: "swap", enabled: true}}).hold, false);
  for (const icon of ["wet", "dry", "pulse", "mark", "tall", "wide"]) {
    assert.equal(bModel({b: {icon, enabled: true}}).icon, icon, `${icon} is a known button picture.`);
    assert.notEqual(iconMarkup(icon), iconMarkup("dot"), `The ${icon} picture is its own.`);
  }
  assert.equal(bModel({b: {icon: "unknown", enabled: true}}).icon, "dot");
});

test("ending a screen-reader A hold releases jump before a pointer tap", () => {
  const {TouchState, updateAButton} = require(file);
  const events = [];
  const state = new TouchState((action, down) => events.push([action, down]));
  const button = {
    dataset: {},
    classList: {toggle() {}},
    setAttribute() {},
  };
  updateAButton(button, state, {a: {icon: "up", hold: true}});
  state.press("assist-jump", "jump");
  updateAButton(button, state, null);
  state.press(1, "jump");
  state.release(1);
  assert.deepEqual(events, [
    ["jump", true],
    ["jump", false],
    ["jump", true],
    ["jump", false],
  ]);
});

test("the phone controls draw only A and B and no Move button", () => {
  const script = fs.readFileSync(file, "utf8");
  assert.doesNotMatch(script, /"Move"/);
  assert.doesNotMatch(script, /\["(repair|diagnose)"/);
  assert.match(script, /\["jump", "Jump"\], \["interact"/);
});

test("action buttons keep a small hit margin around the drawn button", () => {
  assert.match(fs.readFileSync(stylesheet, "utf8"), /\.action-pad button::before\s*{[^}]*inset:\s*-2px/);
});

test("A is green and higher at the right, B is orange and lower to its left", () => {
  const css = fs.readFileSync(stylesheet, "utf8");
  assert.match(css, /\.action-pad \.button-a\s*{[^}]*right:\s*0;[^}]*top:\s*0;/);
  assert.match(css, /\.action-pad \.button-b\s*{[^}]*left:\s*0;[^}]*bottom:\s*0;/);
});

test("a rebuilt phone menu starts on the control the game focused, such as the saved hero", () => {
  const {menuStartId, menuStartTarget} = require(file);
  const heroes = [{id: "a", text: "Max", focused: false}, {id: "b", text: "Jo", focused: true}, {id: "c", text: "Back", focused: false}];
  assert.equal(menuStartId(heroes), "b");
  assert.equal(menuStartId(heroes.map(item => ({...item, focused: item.id === "a"}))), "a");
  assert.equal(menuStartId(heroes.map(item => ({...item, focused: false}))), undefined);

  const slider = {};
  const label = {querySelector: selector => selector === "input" ? slider : null};
  const button = {querySelector: () => null};
  assert.equal(menuStartTarget(label), slider);
  assert.equal(menuStartTarget(button), button);
  assert.equal(menuStartTarget(undefined), undefined);
});

test("any touch on the playing screen asks the game to skip a wipe", () => {
  const script = fs.readFileSync(file, "utf8");
  assert.match(script, /addEventListener\("pointerdown",\s*event => \{\s*if \(event\.pointerType === "touch" && inPlay\(\)\) send\(\{type: "skip"\}\);\s*\}, true\)/);
});

test("the alert stays in the free band between the top buttons and the action pad", () => {
  const css = fs.readFileSync(stylesheet, "utf8");
  const rule = css.match(/#mobile-error\s*{([^}]*)}/)[1];
  assert.match(rule, /left:\s*50%/, "The left half belongs to the stick.");
  assert.match(rule, /top:\s*calc\(var\(--edge\) \+ 44px \+ var\(--gap\)\)/, "Below Pause and the status strip.");
  assert.doesNotMatch(rule, /\bbottom:/, "Not pinned over the action pad.");
  assert.match(rule, /--pad-height:\s*calc\(2 \* clamp\(44px, 12vmin, 56px\) \+ var\(--gap\)\)/);
  assert.match(rule, /max-height:[^;]*var\(--pad-height\)/, "Tall text scrolls instead of reaching the action pad.");
  assert.match(rule, /align-items:\s*flex-start/, "Overflow starts at the scroll origin.");
  assert.match(rule, /touch-action:\s*pan-y/, "The alert can be swiped vertically.");
  assert.match(css, /--key:\s*clamp\(44px, 12vmin, 56px\)/, "The pad height used above matches the real keys.");
  const script = fs.readFileSync(file, "utf8");
  assert.match(script, /noticeText\.setAttribute\("role", "alert"\)/);
  assert.match(script, /element\("button", "Dismiss", notice\)/);
  assert.match(script, /closest\("button:not\(\[data-action\]\), #mobile-tasks, #mobile-error"\)/, "Single-finger scrolling stays available inside the alert.");
});
