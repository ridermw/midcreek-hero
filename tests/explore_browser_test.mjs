import assert from "node:assert/strict";
import {mkdir, writeFile} from "node:fs/promises";
import {join} from "node:path";
import {setTimeout as delay} from "node:timers/promises";
import {connectBrowser} from "./browser_cdp.mjs";

// Open the export in a dedicated fresh Chromium profile before running.
const [endpoint, url, output] = process.argv.slice(2);
await mkdir(output, {recursive: true});
const {cdp, evaluate, errors, consoleErrors, disconnect} = await connectBrowser(endpoint, url);

async function capture(name) {
  const {data} = await cdp("Page.captureScreenshot", {format: "png"});
  await writeFile(join(output, `${name}.png`), Buffer.from(data, "base64"));
  console.log(name);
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

try {
  await cdp("Runtime.enable");
  await cdp("Page.bringToFront");
  await load(1280, 720, false);
  await capture("desktop-title");
  assert.equal(errors.length, 0);
  assert.equal(consoleErrors.length, 0);
} finally {
  await disconnect();
}
