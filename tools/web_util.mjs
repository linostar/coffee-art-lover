// Shared by smoke_web.mjs and e2e_web.mjs: a server for web builds, headless Chrome, and a page
// that collects the console and every problem.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, join, resolve, sep } from 'node:path';
import { chromium } from 'playwright';

export const root = resolve(import.meta.dirname, '..');
export const DESKTOP = { viewport: { width: 1280, height: 720 } };
export const PHONE = { viewport: { width: 844, height: 390 }, deviceScaleFactor: 3, hasTouch: true, isMobile: true };
const TIMEOUT_MS = 30000;
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' };

export function assert(ok, message) {
  if (!ok) throw new Error(message);
}

// Serves the build in `dir` and starts Chrome, which draws with the CPU (the same on every machine)
// or with the GPU of a Mac. Returns { url, browser, close }.
export async function serve(dir, { gpu = false } = {}) {
  const server = createServer(async (req, res) => {
    const path = resolve(join(dir, decodeURIComponent(new URL(req.url, 'http://localhost').pathname)));
    const body = path.startsWith(resolve(dir) + sep) ? await readFile(path).catch(() => null) : null;
    if (body === null) return res.writeHead(404).end();
    res.writeHead(200, { 'Content-Type': MIME[extname(path)] ?? 'application/octet-stream' }).end(body);
  });
  await new Promise((ok, fail) => server.once('error', fail).listen(0, '127.0.0.1', ok));
  const browser = await chromium.launch({ channel: 'chrome', headless: true, args: gpu ? ['--use-angle=metal'] : ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  return {
    browser,
    url: `http://127.0.0.1:${server.address().port}/index.html`,
    close: async () => { await browser.close(); server.close(); },
  };
}

// Opens the game and waits for its title screen. `start` is the page position of Start.
// `problems` has every console, script and page error and every failed request.
// `loudness()` is [the state of the audio, the largest sample of the last 0.7 s that goes to the speakers].
export async function openGame(site, contextOptions) {
  const context = await site.browser.newContext(contextOptions);
  const page = await context.newPage();
  const game = { context, page, logs: [], problems: [], start: null };
  page.on('console', (m) => (m.type() === 'error' || /SCRIPT ERROR/.test(m.text()) ? game.problems : game.logs).push(m.text()));
  page.on('pageerror', (e) => game.problems.push(`page error: ${e.message}`));
  page.on('requestfailed', (r) => game.problems.push(`request failed: ${r.url()}`));
  page.on('response', (r) => { if (r.status() >= 400) game.problems.push(`HTTP ${r.status()}: ${r.url()}`); });
  // Polls `find` until it gives a value. A problem in the browser ends the wait at once.
  game.waitFor = async (what, find, timeout = TIMEOUT_MS) => {
    for (const deadline = Date.now() + timeout; Date.now() < deadline;) {
      const found = await find();
      if (found) return found;
      assert(game.problems.length === 0, `errors in the browser while waiting for ${what}`);
      await page.waitForTimeout(30);
    }
    throw new Error(`timed out waiting for ${what}`);
  };
  const cdp = await context.newCDPSession(page);
  game.touch = (type, ...points) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) });
  await page.addInitScript(() => {
    const connect = AudioNode.prototype.connect;
    const meters = new Map();
    AudioNode.prototype.connect = function (to, ...rest) {
      if (to instanceof AudioDestinationNode) {
        if (!meters.has(to.context)) meters.set(to.context, new AnalyserNode(to.context, { fftSize: 32768 }));
        connect.call(this, meters.get(to.context));
      }
      return connect.call(this, to, ...rest);
    };
    window.loudness = () => {
      const [[context, meter]] = meters;
      const samples = new Float32Array(meter.fftSize);
      meter.getFloatTimeDomainData(samples);
      return [context.state, Math.max(...samples.map(Math.abs))];
    };
  });
  game.loudness = () => page.evaluate(() => window.loudness());
  await page.goto(site.url, { timeout: TIMEOUT_MS });
  const ready = await game.waitFor('the "[Main] Ready" line', () =>
    game.logs.map((l) => l.match(/^\[Main\] Ready, Start at ([\d.]+) ([\d.]+)$/)).find(Boolean));
  const { width, height } = contextOptions.viewport;
  game.start = [width * Number(ready[1]), height * Number(ready[2])];
  await page.waitForTimeout(300);
  return game;
}
