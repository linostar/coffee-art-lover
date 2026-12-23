// Smoke test of web builds in headless Chrome: the title screen, and Start opens the counter.
// Desktop: a mouse click. Phone in landscape: turned to portrait and back, a touchend that the
// browser loses, then a tap. Start must be pressed exactly once. It fails on any page error,
// console error, script error, failed request, missing touch CSS or blank canvas.
// Before the first touch there is silence, and after it the page gives real sound to the speakers.
// Only a debug export reports GDScript runtime errors, so build_web.sh gives both builds.
// Usage: node tools/smoke_web.mjs <build dir>...   Screenshots: build/smoke/<build dir name>-*.png
import { mkdir, rm } from 'node:fs/promises';
import { basename, join } from 'node:path';
import { assert, DESKTOP, openGame, PHONE, root, serve } from './web_util.mjs';

const shotDir = join(root, 'build', 'smoke');
// A blank canvas has one colour. Smooth text alone gives far more than this.
const MIN_COLORS = 16;

// Distinct colours in a screenshot, counted up to MIN_COLORS.
function countColors(page, png) {
  return page.evaluate(async ([data, max]) => {
    const image = await createImageBitmap(await (await fetch(`data:image/png;base64,${data}`)).blob());
    const context = new OffscreenCanvas(image.width, image.height).getContext('2d');
    context.drawImage(image, 0, 0);
    const colors = new Set();
    for (const pixel of new Uint32Array(context.getImageData(0, 0, image.width, image.height).data.buffer)) {
      colors.add(pixel);
      if (colors.size >= max) break;
    }
    return colors.size;
  }, [png.toString('base64'), MIN_COLORS]);
}

// Turns to portrait and back, then presses Start with a touch whose touchend the page never sees.
async function phoneTrouble({ page, logs, touch, start, waitFor }, shot) {
  await page.setViewportSize({ width: PHONE.viewport.height, height: PHONE.viewport.width });
  await waitFor('the rotate hint in portrait', () => logs.at(-1) === '[Main] Rotate hint on');
  await page.waitForTimeout(500);
  await shot('portrait');
  await page.setViewportSize(PHONE.viewport);
  await waitFor('the rotate hint to go in landscape', () => logs.at(-1) === '[Main] Rotate hint off');
  await page.waitForTimeout(500);
  await touch('touchStart', [...start, 1834729]);
  await page.waitForTimeout(150);
  // A window listener runs before every listener of the page and the engine.
  await page.evaluate(() => window.addEventListener('touchend', (e) => e.stopImmediatePropagation(), { capture: true, once: true }));
  await touch('touchEnd');
  await page.waitForTimeout(150);
}

async function smoke(site, build, run, options) {
  let game;
  try {
    game = await openGame(site, options);
    const { page, logs, problems, touch, start, waitFor } = game;
    const shot = (tag) => page.screenshot({ path: join(shotDir, `${build}-${run}-${tag}.png`) });
    const presses = () => logs.filter((l) => l === '[Main] Start pressed').length;
    const colors = await countColors(page, await shot('title'));
    assert(colors >= MIN_COLORS, `the canvas is blank (${colors} colours)`);
    const css = await page.locator('canvas').evaluate((c) => {
      const style = getComputedStyle(c);
      return [style.touchAction, style.overscrollBehavior, style.userSelect].join();
    });
    assert(css === 'none,none,none', `touch CSS is not applied: ${css}`);
    const [, before] = await game.loudness();
    assert(before === 0, `sound before the first input (${before})`);
    if (options.hasTouch) {
      await phoneTrouble(game, shot);
      assert(presses() === 0, 'a lost touchend pressed Start');
      await touch('touchStart', [...start, 1834730]);
      await page.waitForTimeout(100);
      await touch('touchEnd');
    } else {
      await page.mouse.click(...start);
    }
    await waitFor('Start to answer', () => presses() > 0);
    await waitFor('the first customer', () => logs.some((l) => l.startsWith('[Counter] order ')));
    // The door bell comes at once, and the music fades in.
    const [state, loud] = await waitFor('sound after the first input', async () => {
      const heard = await game.loudness();
      return heard[1] > 0.02 && heard;
    });
    assert(state === 'running' && loud < 1, `the audio is ${state}, with a peak of ${loud}`);
    // Errors need a moment to arrive.
    await page.waitForTimeout(500);
    await shot('started');
    assert(presses() === 1, `one tap pressed Start ${presses()} times`);
    assert(problems.length === 0, 'errors in the browser');
    console.log(`smoke ${build} ${run}: OK`);
    return true;
  } catch (error) {
    console.error(`FAIL smoke ${build} ${run}: ${error.message}`);
    for (const line of [...(game?.problems ?? []), ...(game?.logs.slice(-10) ?? [])]) console.error(`  ${line}`);
    return false;
  } finally {
    await game?.context.close();
  }
}

const builds = process.argv.slice(2);
assert(builds.length > 0, 'usage: node tools/smoke_web.mjs <build dir>...');
await rm(shotDir, { recursive: true, force: true });
await mkdir(shotDir, { recursive: true });
let ok = true;
for (const dir of builds) {
  // The GPU of a Mac: the software renderer takes about 4 processor cores.
  const site = await serve(dir, { gpu: process.platform === 'darwin' });
  try {
    ok = (await smoke(site, basename(dir), 'desktop', DESKTOP)) && ok;
    ok = (await smoke(site, basename(dir), 'mobile', PHONE)) && ok;
  } finally {
    await site.close();
  }
}
process.exit(ok ? 0 : 1);
