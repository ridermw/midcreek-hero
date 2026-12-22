import assert from "node:assert/strict";
import {mkdir, writeFile} from "node:fs/promises";
import {join} from "node:path";
import {setTimeout as delay} from "node:timers/promises";
import {connectBrowser} from "./browser_cdp.mjs";

// Open the export in a dedicated fresh Chromium profile before running.
const [endpoint, url, output] = process.argv.slice(2);
await mkdir(output, {recursive: true});
const {cdp, evaluate, errors, consoleErrors, disconnect} = await connectBrowser(endpoint, url);

async function capture(name, scale = 1) {
  const [width, height] = await evaluate("[innerWidth, innerHeight]");
  const {data} = await cdp("Page.captureScreenshot", {
    format: "png", clip: {x: 0, y: 0, width, height, scale},
  });
  await writeFile(join(output, `${name}.png`), Buffer.from(data, "base64"));
  console.log(name);
  return data;
}

async function load(width, height, mobile) {
  await cdp("Emulation.setDeviceMetricsOverride", {
    width, height, screenWidth: width, screenHeight: height, deviceScaleFactor: 1, mobile,
  });
  await cdp("Emulation.setTouchEmulationEnabled", {enabled: mobile});
  await cdp("Page.reload");
  await delay(1000);
  for (let i = 0; i < 300; i++) {
    if (await evaluate('document.querySelector("#canvas")?.checkVisibility({visibilityProperty:true}) && !document.querySelector("#status")')) {
      await delay(1500);
      return;
    }
    await delay(100);
  }
  assert.fail("Export did not become visible");
}

async function key(key, ms = 65) {
  const windowsVirtualKeyCode = {ArrowUp: 38, ArrowDown: 40, ArrowLeft: 37, ArrowRight: 39, Enter: 13, Escape: 27}[key];
  const event = {key, code: key, windowsVirtualKeyCode};
  await cdp("Input.dispatchKeyEvent", {...event, type: "keyDown"});
  await delay(ms);
  await cdp("Input.dispatchKeyEvent", {...event, type: "keyUp"});
  await delay(130);
}

async function touch(type, ...touchPoints) {
  await cdp("Input.dispatchTouchEvent", {type, touchPoints});
}

async function tap(text) {
  for (let i = 0; i < 50; i++) {
    const point = await evaluate(`(() => {
      const node = [...document.querySelectorAll("#mobile-menu button, #mobile-pause")]
        .find(b => !b.disabled && b.textContent === ${JSON.stringify(text)});
      if (!node) return null;
      const r = node.getBoundingClientRect();
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const hit = document.elementFromPoint(x, y);
      if (r.width && r.height && (hit === node || hit === document.querySelector("#canvas"))) return {x, y, id: 1};
    })()`);
    if (point) {
      await touch("touchStart", point);
      await delay(80);
      await touch("touchEnd");
      await delay(300);
      return;
    }
    await delay(100);
  }
  assert.fail(`Missing touch target: ${text}`);
}

async function stick(direction, ms) {
  const origin = {x: 120, y: 290, id: 1};
  await touch("touchStart", origin);
  await delay(80);
  const [dx, dy] = {ArrowRight: [45, 0], ArrowLeft: [-45, 0], ArrowUp: [0, -45]}[direction];
  await touch("touchMove", {...origin, x: origin.x + dx, y: origin.y + dy});
  await delay(ms);
  await touch("touchEnd");
  await delay(180);
}

// Read only the exported game's persisted save, never the engine filesystem.
async function save(label) {
  await delay(1200);
  const bytes = await evaluate(`new Promise((resolve, reject) => {
    const request = indexedDB.open("/userfs");
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains("FILE_DATA")) {
        db.close();
        return reject(new Error("Godot storage is not mounted"));
      }
      const tx = db.transaction("FILE_DATA", "readonly");
      tx.onabort = () => reject(tx.error);
      const file = tx.objectStore("FILE_DATA").get("/userfs/godot/app_userdata/Midcreek Hero/save.json");
      tx.oncomplete = () => {
        db.close();
        resolve(file.result ? Array.from(file.result.contents) : null);
      };
    };
  })`);
  const data = bytes && JSON.parse(Buffer.from(bytes).toString());
  console.log(label, data ? {levels: data.levels, unlocked: data.unlocked} : "no save.json");
  if (data) {
    assert.deepEqual(data.levels, {});
    assert.deepEqual(data.unlocked, ["01"]);
  }
  return bytes;
}

// Read the rendered keyboard hint, not the game's position or input state.
async function keyboardHint() {
  const clip = {x: 176, y: 660, width: 294, height: 52, scale: 1};
  const {data} = await cdp("Page.captureScreenshot", {format: "png", clip});
  return evaluate(`(async () => {
    const image = new Image();
    image.src = "data:image/png;base64,${data}";
    await image.decode();
    const ctx = new OffscreenCanvas(image.width, image.height).getContext("2d");
    ctx.drawImage(image, 0, 0);
    const pixels = ctx.getImageData(0, 0, image.width, image.height).data;
    let white = 0;
    for (let i = 0; i < pixels.length; i += 4) {
      if (Math.min(pixels[i], pixels[i+1], pixels[i+2]) > 200) white++;
    }
    return white > 20;
  })()`);
}

async function exitLeft(prefix, mobile, approach) {
  const move = mobile ? stick : key;
  await move("ArrowLeft", approach);
  for (let step = 0; step < 20; step++) {
    await delay(180);
    const ready = mobile ? await evaluate('document.querySelector("#mobile-prompt").textContent.includes("Exit")') : await keyboardHint();
    if (ready) {
      await capture(`${prefix}-door`);
      await move("ArrowUp", 200);
      await delay(500);
      return capture(`${prefix}-exit`);
    }
    await move("ArrowLeft", 85);
  }
  await capture(`${prefix}-miss`);
  assert.fail(`${prefix}: did not find Exit prompt`);
}

async function pump(mobile) {
  const move = mobile ? stick : key;
  const prefix = mobile ? "touch" : "desktop";
  await move("ArrowRight", 1250);
  await capture(`${prefix}-ladder`);
  if (!mobile) {
    await move("ArrowRight", 850);
    await capture("liquid");
  }
  return exitLeft(prefix, mobile, mobile ? 780 : 1600);
}

async function explore(mobile, existing = false) {
  const prefix = existing ? "existing" : mobile ? "touch" : "desktop";
  await capture(`${prefix}-title`);
  const before = await save(`${prefix} before`);
  assert.equal(before !== null, existing, "Use a fresh profile and verify campaign persistence after Start");
  if (mobile) await tap("Explore");
  else {
    await key("ArrowDown");
    await key("Enter");
  }
  await delay(400);
  const selection = await capture(`${prefix}-select`);
  const levels = existing ? [15] : [11, 15, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14];
  // Inspect the captures for each environment, the Explore label and movement.
  for (const n of levels) {
    const id = String(n).padStart(2, "0");
    if (mobile) await tap(id);
    else {
      // Focus wraps through Back, the sixteenth item.
      const up = n > 9;
      for (let i = 0; i < (up ? 17 - n : n - 1); i++) await key(up ? "ArrowUp" : "ArrowDown");
      await key("Enter");
    }
    await delay(900);
    if (mobile) assert.match(await evaluate('document.querySelector("#mobile-status").textContent'), /Explore/);
    await capture(`${prefix}-${id}`, n === 11 || n === 15 ? 1 : 0.25);
    if (n === 11) {
      const result = await pump(mobile);
      assert.ok(result === selection, `${prefix}: Up should return to selection`);
    } else if (n === 15 && !mobile) {
      const result = await exitLeft(existing ? "existing" : "final", false, 240);
      assert.ok(result === selection, "Level 15 should return to selection");
    } else if (mobile) {
      await tap("Pause");
      await tap("Quit to level select");
    } else {
      await key("Escape");
      await key("ArrowUp");
      await key("Enter");
    }
    await delay(350);
  }
  if (mobile) await tap("Back");
  else {
    await key("ArrowUp");
    await key("Enter");
  }
  await capture(`${prefix}-back`);
  assert.deepEqual(await save(`${prefix} after`), before);
  await load(...(mobile ? [844, 390, true] : [1280, 720, false]));
  assert.deepEqual(await save(`${prefix} reload`), before);
}

try {
  await cdp("Runtime.enable");
  await cdp("Page.bringToFront");
  await load(1280, 720, false);
  await explore(false);
  await load(844, 390, true);
  await explore(true);
  await load(1280, 720, false);
  await key("Enter");
  await key("Enter");
  await delay(400);
  await capture("campaign-locks");
  await key("Enter");
  await delay(1200);
  await capture("campaign-start");
  await delay(2200);
  await capture("campaign-countdown");
  await load(1280, 720, false);
  await explore(false, true);
  assert.equal(errors.length, 0);
  assert.equal(consoleErrors.length, 0);
} finally {
  await disconnect();
}
