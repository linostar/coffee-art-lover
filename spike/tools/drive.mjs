// Drives the web export with synthetic touch in installed Chrome.
// node tools/drive.mjs [heart tulip rosetta pen steam perf]   (default: all)
// Env: SOFT=1 uses the software renderer. NOCUT=1 must fail the heart check. Shots go to spike/shots/.
import { createServer } from 'node:http';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const shots = join(root, 'shots');
mkdirSync(shots, { recursive: true });
const want = process.argv.slice(2);
const on = (n) => want.length === 0 || want.includes(n);
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' };
const server = createServer((req, res) => {
  try {
    const f = req.url.split('?')[0].replaceAll('..', '');
    const body = readFileSync(join(root, 'build/web', f));
    res.writeHead(200, { 'Content-Type': MIME[extname(f)] ?? 'application/octet-stream' }).end(body);
  } catch { res.writeHead(req.url.includes('favicon') ? 204 : 404).end(); }
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const url = `http://127.0.0.1:${server.address().port}/index.html`;

const VIEW = { width: 844, height: 390 };
const scale = Math.min(VIEW.width / 1280, VIEW.height / 720);
const W = VIEW.width / scale;
const CUP = 262, GRIP = [105, -125], CENTRE = [W / 2, 372];
const page = (x, y) => ({ x: x * scale, y: y * scale });
const cup = ([x, y]) => page(CENTRE[0] + x * CUP + GRIP[0], CENTRE[1] + y * CUP + GRIP[1]);
const jug = ([x, y]) => page(W / 2 + x * 200, 190 + (1 - y) * 470);
const failures = [];

async function open(uncapped = false) {
  const args = process.env.SOFT ? ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] : ['--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'];
  if (uncapped) args.push('--disable-frame-rate-limit', '--disable-gpu-vsync');
  const browser = await chromium.launch({ channel: 'chrome', headless: true, args });
  const context = await browser.newContext({ viewport: VIEW, deviceScaleFactor: 3, hasTouch: true, isMobile: true });
  const p = await context.newPage();
  const logs = [];
  p.on('console', (m) => { logs.push(m.text()); if (m.type() === 'error') failures.push(`console: ${m.text()}`); });
  p.on('pageerror', (e) => failures.push(`page: ${e.message}`));
  await p.addInitScript(() => {
    window.__f = { t: [], cpu: [] };
    const raf = window.requestAnimationFrame.bind(window);
    window.requestAnimationFrame = (cb) => raf((t) => {
      const a = performance.now(); cb(t); window.__f.t.push(a); window.__f.cpu.push(performance.now() - a);
    });
  });
  await p.goto(url);
  const cdp = await context.newCDPSession(p);
  const touch = (type, pt) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pt ? [{ ...pt, id: 7 }] : [] });
  const log = async (re) => {
    for (let i = 0; i < 300; i++) { const l = logs.find((x) => re.test(x)); if (l) return l; await p.waitForTimeout(50); }
    throw new Error(`no log ${re}; last: ${logs.slice(-5).join(' | ')}`);
  };
  await log(/\[Pour\] reset/);
  await p.waitForTimeout(500);
  return {
    browser, p, cdp, logs, log,
    tap: async (x, y) => { const pt = page(x, y); await touch('touchStart', pt); await p.waitForTimeout(60); await touch('touchEnd'); await p.waitForTimeout(200); },
    // strokes: [{ s: seconds, at: (0..1) => [x, y] }], one touch, wall clock
    stroke: async (map, parts) => {
      await touch('touchStart', map(parts[0].at(0)));
      for (const part of parts) {
        const t0 = Date.now();
        for (let k = 0; k < 1;) {
          k = Math.min(1, (Date.now() - t0) / 1000 / part.s);
          await touch('touchMove', map(part.at(k)));
          await p.waitForTimeout(6);
        }
        if (part.shot) await p.screenshot({ path: join(shots, part.shot) });
      }
      await touch('touchEnd');
      await p.waitForTimeout(250);
    },
    shot: (name) => p.screenshot({ path: join(shots, name) }),
  };
}

const line = (a, b, s, more = {}) => ({ s, at: (k) => [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k], ...more });
const hold = (a, s, more) => line(a, a, s, more);
const circle = (r, turns, s) => ({ s, at: (k) => [r * Math.sin(k * turns * 6.283), r * Math.cos(k * turns * 6.283) - r] });
const wiggle = (a, b, amp0, amp1, hz, s, more = {}) => ({ s, at: (k) => {
  const amp = amp0 + (amp1 - amp0) * k;
  return [a[0] + (b[0] - a[0]) * k + amp * Math.sin(k * s * hz * 6.283), a[1] + (b[1] - a[1]) * k];
}, ...more });
const BASE = circle(0.25, 2, 1.9); // the first, sinking pour

const PATTERNS = {
  heart: [[BASE], [hold([0, 0], 4.2, { shot: 'blob.png' }), line([0, 0], [0, -0.6], 0.3), line([0, -0.6], [0, 0.88], 0.6)]],
  tulip: [[BASE], [hold([0, 0.1], 1.8)], [hold([0, -0.2], 1.5)], [hold([0, -0.45], 1.2), line([0, -0.45], [0, -0.85], 0.25), line([0, -0.85], [0, 0.88], 0.7)]],
  rosetta: [[BASE], [wiggle([0, 0.1], [0, 0.05], 0.3, 0.3, 2.2, 1.36), wiggle([0, 0.05], [0, -0.65], 0.3, 0.06, 2.2, 3.18), line([0, -0.65], [0, -0.88], 0.13), line([0, -0.88], [0, 0.88], 0.7)]],
};

if (process.env.NOCUT) PATTERNS.heart = [[BASE], [hold([0, 0], 4.2)]]; // proves that the heart check can fail

function measure(mask) {
  const n = 64, at = (x, y) => x >= 0 && x < n && mask[y * n + x] === '#';
  let inside = 0, count = 0, sx = 0;
  const rows = Array(n).fill(0);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    if (Math.hypot(x - 31.5, y - 31.5) < 32) inside++;
    if (at(x, y)) { count++; sx += x; rows[y]++; }
  }
  const cx = sx / count;
  let same = 0, all = 0;
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const a = at(x, y), b = at(Math.round(2 * cx - x), y);
    if (a || b) all++;
    if (a && b) same++;
  }
  // runs down the axis columns = number of layers
  const layers = Math.max(...[-6, -5, -4, 4, 5, 6].map((d) => {
    let runs = 0; const x = Math.round(cx) + d;
    for (let y = 1; y < n; y++) if (at(x, y) && !at(x, y - 1)) runs++;
    return runs;
  }));
  const top = rows.findIndex((r) => r > 0), bottom = n - 1 - [...rows].reverse().findIndex((r) => r > 0);
  const row = (f) => rows[Math.round(top + (bottom - top) * f)];
  return { coverage: count / inside, symmetry: same / all, layers, wide: row(0.3), point: row(0.9),
    notch: rows.length && [...Array(8).keys()].some((k) => !at(Math.round(cx), top + k)) };
}

const release = (s) => { const l = s.logs.filter((x) => x.startsWith('[Pour] release')).at(-1); return { mask: l.split('mask=')[1], head: l.split(' mask=')[0] }; };

if (['heart', 'tulip', 'rosetta', 'pen', 'steam'].some(on)) {
  const s = await open();
  console.log('renderer:', await s.p.evaluate(() => {
    const gl = document.createElement('canvas').getContext('webgl2');
    return gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL);
  }));
  for (const [name, strokes] of Object.entries(PATTERNS)) {
    if (!on(name)) continue;
    await s.tap(110, 292); // New pour
    for (const st of strokes) await s.stroke(cup, st);
    await s.shot(`${name}.png`);
    const r = release(s), m = measure(r.mask);
    console.log(name, r.head, JSON.stringify(m, (_, v) => typeof v === 'number' ? +v.toFixed(3) : v));
    if (process.env.MASK) console.log(r.mask.match(/.{64}/g).filter((_, i) => i % 2 === 0).join('\n'));
    if (name === 'heart') {
      if (m.coverage < 0.12 || m.coverage > 0.5) failures.push(`heart coverage ${m.coverage}`);
      if (m.symmetry < 0.85) failures.push(`heart symmetry ${m.symmetry}`);
      if (m.point > m.wide * 0.5) failures.push(`heart has no point: ${m.point} vs ${m.wide}`);
      if (!m.notch) failures.push('heart has no notch');
    }
  }
  if (on('pen')) {
    await s.tap(110, 292);
    await s.stroke(cup, [BASE]);
    await s.stroke(cup, [hold([0, 0], 4)]);
    await s.tap(110, 392); // Use pen
    for (let i = 0; i < 6; i++) {
      const a = (i * Math.PI) / 3, d = [Math.sin(a), Math.cos(a)];
      const [from, to] = i % 2 ? [0.8, 0.2] : [0.15, 0.8];
      await s.stroke(cup, [line(d.map((v) => v * from), d.map((v) => v * to), 0.6)]);
    }
    await s.shot('pen.png');
  }
  if (on('steam')) {
    await s.tap(110, 166);
    await s.log(/\[Steam\] ready/);
    // Down to just under the surface off-centre (hiss), then deeper (roll), then too deep (screech).
    await s.stroke(jug, [line([0, 0.8], [0.5, 0.405], 0.5), line([0.5, 0.405], [0.5, 0.51], 2.6, { shot: 'steam-hiss.png' }),
      line([0.5, 0.51], [0.5, 0.40], 0.3), hold([0.5, 0.40], 8.3, { shot: 'steam-roll.png' })]);
    await s.p.waitForTimeout(300);
    await s.shot('steam-done.png');
    await s.tap(110, 292); // New milk
    await s.stroke(jug, [line([0, 0.8], [0.5, 0.445], 0.4), line([0.5, 0.445], [0.5, 0.53], 2.4, { shot: 'steam-splutter.png' })]);
    await s.stroke(jug, [line([0.5, 0.53], [0, 0.1], 0.4), hold([0, 0.1], 0.8, { shot: 'steam-screech.png' })]);
    s.logs.filter((l) => l.startsWith('[Steam]')).forEach((l) => console.log(l));
    for (const w of ['Hiss', 'Rolling', 'Splutter', 'Screech', 'Good heat']) if (!s.logs.some((l) => l.startsWith(`[Steam] ${w}`))) failures.push(`steam never reached ${w}`);
  }
  await s.browser.close();
}

const stats = (a) => { const b = [...a].sort((x, y) => x - y), q = (f) => +b[Math.floor((b.length - 1) * f)].toFixed(2); return { mean: +(a.reduce((x, y) => x + y, 0) / a.length).toFixed(2), p50: q(0.5), p95: q(0.95), p99: q(0.99), max: q(1) }; };
if (on('perf')) {
  for (const uncapped of [false, true]) for (const slow of [1, 4]) {
    const s = await open(uncapped);
    const record = async (name, run) => {
      await s.p.evaluate(() => { window.__f.t.length = 0; window.__f.cpu.length = 0; });
      await run();
      const f = await s.p.evaluate(() => window.__f);
      const gaps = f.t.slice(1).map((t, i) => t - f.t[i]);
      console.log(`perf ${uncapped ? 'uncapped' : 'vsync'} cpu/${slow} ${name}: frames ${gaps.length}, over 20 ms ${gaps.filter((g) => g > 20).length}, frame ms ${JSON.stringify(stats(gaps))}, main thread ms ${JSON.stringify(stats(f.cpu))}`);
    };
    await s.cdp.send('Emulation.setCPUThrottlingRate', { rate: slow });
    await record('idle', () => s.p.waitForTimeout(3000));
    await s.stroke(cup, [BASE]);
    await record('pour', () => s.stroke(cup, PATTERNS.rosetta[1]));
    await s.shot(`rosetta-${uncapped ? 'uncapped' : 'vsync'}-cpu${slow}.png`);
    await s.tap(110, 166);
    await s.log(/\[Steam\] ready/);
    await record('steam', () => s.stroke(jug, [line([0, 0.8], [0.5, 0.4], 0.5), hold([0.5, 0.4], 5)]));
    await s.browser.close();
  }
}
if (failures.length) { console.error('FAIL', failures); process.exit(1); }
console.log('PASS'); process.exit(0);
