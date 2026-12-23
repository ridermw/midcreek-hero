import assert from "node:assert/strict";
import {mkdir, writeFile} from "node:fs/promises";
import {connectBrowser} from "./browser_cdp.mjs";

// Two thumbs on the exported game, sent as real touches. Chromium only: Safari on iOS needs a real phone.
const [endpoint, url, output, tries = "3"] = process.argv.slice(2);
assert.ok(output, "Supply a CDP endpoint, the local game URL and an evidence directory.");
await mkdir(output, {recursive: true});
const {cdp, evaluate, errors, disconnect} = await connectBrowser(endpoint, url);
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
async function wait(expression) {
  for (let i = 0; i < 300; i++) {
    if (await evaluate(expression)) return;
    await delay(100);
  }
  throw new Error("Timed out: " + expression);
}
async function touch(type, ...points) {
  const sent = Date.now();
  await cdp("Input.dispatchTouchEvent", {type, touchPoints: points.map(({x, y}, id) => ({x, y, id: id + 1}))});
  // A stalled page never sees the touch, so Chromium applies none of the page's touch rules.
  assert.ok(Date.now() - sent < 2000, "The page stalled. Start a fresh browser and run this again.");
}
async function screenshot(name) {
  const {data} = await cdp("Page.captureScreenshot", {format: "png"});
  await writeFile(`${output}/${name}.png`, Buffer.from(data, "base64"));
}
const at = (selector, fx = .5, fy = .5) => evaluate(`(() => {
  const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect();
  return {x: r.x + r.width * ${fx}, y: r.y + r.height * ${fy}};
})()`);
async function menuButton(text) {
  const spot = `(() => {
    const node = [...document.querySelectorAll("#mobile-menu button")].find(n => n.textContent === ${JSON.stringify(text)});
    const r = node?.getBoundingClientRect();
    return r?.width > 5 ? {x: r.x + r.width / 2, y: r.y + r.height / 2} : null;
  })()`;
  await wait(spot + " !== null");
  await delay(400);
  await touch("touchStart", await evaluate(spot));
  await delay(70);
  await touch("touchEnd");
}
const playing = 'document.body.classList.contains("mobile-playing")';
async function startLevel() {
  await cdp("Page.navigate", {url});
  await delay(500);
  await wait('document.querySelector("#mobile-menu button")?.textContent === "Start"');
  for (const text of ["Start", "Woman", "01  Cold Aisle Onboarding"]) await menuButton(text);
  await wait(playing);
  await delay(800);
}
const view = () => evaluate(`(() => {
  const v = visualViewport;
  const parts = document.querySelectorAll("#canvas, .action-pad button:not([hidden]), #mobile-pause, #mobile-tasks, .movement-alternatives-toggle");
  const outside = [...parts].filter(n => {
    const r = n.getBoundingClientRect();
    return r.width && (r.left < v.offsetLeft - 1 || r.top < v.offsetTop - 1 || r.right > v.offsetLeft + v.width + 1 || r.bottom > v.offsetTop + v.height + 1);
  }).length;
  return {scale: Math.round(v.scale * 100) / 100, left: Math.round(v.offsetLeft), top: Math.round(v.offsetTop), outside};
})()`);
const FIT = {scale: 1, left: 0, top: 0, outside: 0};
async function spread(a, b, pixels = 5) {
  const direction = b.x >= a.x ? 1 : -1;
  await touch("touchStart", a);
  await delay(40);
  await touch("touchStart", a, b);
  for (let i = 1; i <= 12; i++) {
    const move = direction * pixels * i;
    await touch("touchMove", {x: a.x - move, y: a.y + i}, {x: b.x + move, y: b.y - i});
    await delay(16);
  }
  await touch("touchEnd");
}
async function taps(times, held, gap, ...spots) {
  for (let i = 0; i < times; i++) {
    for (const spot of spots) {
      await touch("touchStart", spot);
      await delay(held);
      await touch("touchEnd");
      await delay(gap);
    }
  }
}
const gestures = {
  "both held": async (a, b) => {
    await touch("touchStart", a);
    await delay(40);
    await touch("touchStart", a, b);
    await delay(600);
    await touch("touchEnd");
  },
  "drifting apart": spread,
  "two finger double tap": async (a, b) => {
    for (let i = 0; i < 2; i++) {
      await touch("touchStart", a);
      await delay(15);
      await touch("touchStart", a, b);
      await delay(60);
      await touch("touchEnd");
      await delay(90);
    }
  },
  "tapping in turn": (a, b) => taps(3, 50, 50, a, b),
  "one thumb double tap": a => taps(2, 50, 80, a),
};
const pressed = action => evaluate(`document.querySelector('[data-action="${action}"]').getAttribute("aria-pressed") === "true"`);

try {
  for (const domain of ["Page", "Runtime", "Network"]) await cdp(domain + ".enable");
  await cdp("Network.setCacheDisabled", {cacheDisabled: true});
  await cdp("Emulation.setDeviceMetricsOverride", {width: 844, height: 390, screenWidth: 844, screenHeight: 390,
    deviceScaleFactor: 1, mobile: true, screenOrientation: {type: "landscapePrimary", angle: 90}});
  await cdp("Emulation.setTouchEmulationEnabled", {enabled: true, maxTouchPoints: 5});
  await startLevel();
  const jump = '[data-action="jump"]';
  const spots = {
    "game picture": [{x: 480, y: 120}, {x: 570, y: 150}],
    "joystick and Jump": [{x: 150, y: 270}, await at(jump, .35, .6)],
    "joystick and the gap beside Jump": [{x: 150, y: 270}, {x: 640, y: 360}],
    "prompt and Jump": [{x: 330, y: 372}, await at(jump, .7, .4)],
    "tasks and Jump": [await at("#mobile-tasks", .4, .6), await at(jump)],
    "both on tasks": [await at("#mobile-tasks", .2), await at("#mobile-tasks", .8)],
    "Pause and Jump": [await at("#mobile-pause", .4, .6), await at(jump)],
    "Full screen and Pause": [await at("#mobile-fullscreen", .6, .7), await at("#mobile-pause", .4, .7)],
    "both on Pause": [await at("#mobile-pause", .15), await at("#mobile-pause", .85)],
    "Move and the joystick": [await at(".movement-alternatives-toggle", .8, .3), {x: 230, y: 200}],
  };
  const failures = [];
  for (const [place, thumbs] of Object.entries(spots)) {
    for (const [name, gesture] of Object.entries(gestures)) {
      let zoomed = 0;
      for (let i = 0; i < Number(tries); i++) {
        await gesture(...thumbs);
        await delay(120);
        const result = await view();
        if (result.scale !== 1 || result.left || result.top) {
          zoomed++;
          if (zoomed === 1) await screenshot("zoomed-" + place.replaceAll(" ", "-"));
          await startLevel();
        }
        if (await evaluate("!!document.fullscreenElement")) {
          await evaluate("document.exitFullscreen()");
          await delay(300);
        }
        if (!await evaluate(playing)) {
          await menuButton("Resume");
          await wait(playing);
          await delay(300);
        }
        await evaluate('document.querySelector("#mobile-tasks").open = false; MidcreekTouch.releaseAll()');
      }
      console.log(`${zoomed}/${tries} zoomed: ${place}, ${name}`);
      if (zoomed) failures.push(`${place}, ${name}`);
    }
  }
  assert.deepEqual(failures, [], "Two thumbs never zoom the view during play.");

  // Either thumb can lift first without interrupting the other.
  await startLevel();
  const stick = {x: 150, y: 270}, right = {x: 195, y: 274}, thumb = await at(jump, .3, .7);
  for (const lift of ["Jump", "joystick"]) {
    await touch("touchStart", stick);
    await touch("touchMove", right);
    await touch("touchStart", right, thumb);
    await delay(120);
    assert.deepEqual([await pressed("move_right"), await pressed("jump")], [true, true], "Both thumbs act together.");
    if (lift === "Jump") {
      await cdp("Input.dispatchTouchEvent", {type: "touchEnd", touchPoints: [{...thumb, id: 2}]});
      await delay(120);
      assert.deepEqual([await pressed("move_right"), await pressed("jump")], [true, false], "Lifting Jump keeps running.");
    } else {
      await cdp("Input.dispatchTouchEvent", {type: "touchEnd", touchPoints: [{...right, id: 1}]});
      await delay(120);
      assert.deepEqual([await pressed("move_right"), await pressed("jump")], [false, true], "Lifting the joystick keeps Jump.");
    }
    await touch("touchEnd");
    await delay(200);
  }
  assert.deepEqual(await view(), FIT);

  // A zoom from any other cause clears itself without stopping play.
  await cdp("Emulation.setPageScaleFactor", {pageScaleFactor: 2.5});
  await wait("visualViewport.scale === 1");
  await delay(1200);
  assert.deepEqual(await view(), FIT);
  assert.equal(await evaluate(playing), true, "The reset does not pause the game.");

  // Stand in for a browser that ignores the scripted reset.
  await startLevel();
  await evaluate(`Object.defineProperty(document.querySelector('meta[name="viewport"]'), "content", {set() {}, configurable: true}); 0`);
  await cdp("Emulation.setPageScaleFactor", {pageScaleFactor: 2.5});
  await wait('!document.querySelector("#mobile-zoomed").hidden && !' + playing);
  await delay(300);
  await screenshot("zoom-recovery-notice");
  for (let i = 0; i < 4 && (await view()).scale > 1; i++) {
    await spread({x: 60, y: 200}, {x: 780, y: 210}, -22);
    await delay(300);
  }
  await wait('document.querySelector("#mobile-zoomed").hidden');
  assert.equal((await view()).scale, 1, "Pinching in restores the view without rotating.");
  await screenshot("zoom-recovered");
  await menuButton("Resume");
  await wait(playing);

  // Reading zoom stays available on error text over a menu.
  await cdp("Page.reload");
  await delay(500);
  await wait('document.querySelector("#mobile-menu button")?.textContent === "Start"');
  await evaluate('MidcreekTouch.reportError("Example error text that a player may want to enlarge")');
  await spread({x: 200, y: 358}, {x: 320, y: 362}, 8);
  await delay(400);
  assert.ok((await view()).scale > 1.2, "Error text on a menu can be enlarged.");
  await screenshot("menu-error-zoom");
  await evaluate('document.querySelector("#mobile-error button").click()');
  await wait("visualViewport.scale === 1");
  assert.deepEqual(errors, [], "No browser script exceptions.");
  console.log("MOBILE_ZOOM_BROWSER_TEST_COMPLETE: two thumbs, thumb independence, recovery and menu zoom passed.");
} finally {
  await disconnect();
}
