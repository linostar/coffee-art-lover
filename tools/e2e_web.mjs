// End-to-end test: serves customers on the web build in headless Chrome. Each drink starts at the
// counter (order, "Make it"), and ends there ("Serve", the reaction, "Next customer").
//   keys   all drinks with Assist, keyboard only, desktop
//   touch  all drinks with Assist, phone 844x390, each tap with a new large touch id (like iOS)
//   mouse  all drinks with real gestures, desktop
// Two extra checks: a finger that rests on a button while another one opens the recipe book (touch),
// and the recipe book, a rotation and a focus loss in the middle of a shot (mouse).
// It fails on a console or script error, a step that does not end, a wrong step order, a cup that
// does not match the order, or a missing result. It needs a debug build: the release build hides script errors and has no E2EProbe.
// Usage: node tools/e2e_web.mjs [build dir] [pass...]   (default: build/web_debug, all passes)
// Screenshots: build/e2e/<pass>/<number>-<drink>-<step>.png
import { mkdir, readFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { assert, DESKTOP, openGame, PHONE, root, serve } from './web_util.mjs';

const shotDir = join(root, 'build', 'e2e');
const STEP_TIMEOUT_MS = 60000;
const ASSIST_QUALITY = 0.75;
// Real gestures must do clearly better than a step where no input arrives.
const MIN_MOUSE_QUALITY = 0.5;
// Gives the same orders in each run.
const SHOP_SEED = 1;
const data = async (file) => JSON.parse(await readFile(join(root, 'game', 'data', `${file}.json`), 'utf8'));
const DRINKS = await data('drinks');
const BEANS = await data('beans');
const MILKS = await data('milks');

// --- The game, seen from outside ---

// The value of a Godot Expression in the running game (see E2EProbe).
async function ask(game, code) {
  return JSON.parse(await game.page.evaluate((c) => { window.e2e(c); return window.e2e_answer; }, code));
}

// The first button whose text matches, or undefined.
async function findButton(game, pattern) {
  return (await ask(game, 'buttons()')).find((b) => pattern.test(b.text));
}

// The same, when it shows. A page that has just opened puts its buttons in place one frame later.
async function waitForButton(game, pattern) {
  await game.waitFor(`the button ${pattern}`, () => findButton(game, pattern));
  await game.page.waitForTimeout(50);
  return game.waitFor(`the button ${pattern}`, () => findButton(game, pattern));
}

async function clickButton(game, pattern) {
  const button = await waitForButton(game, pattern);
  await game.page.mouse.click(button.x, button.y);
  return button;
}

const wait = (game, ms) => game.page.waitForTimeout(ms);
const count = (game, line) => game.logs.filter((l) => l.startsWith(line)).length;

async function waitForCount(game, line, wanted) {
  await game.waitFor(`"${line}" (${wanted} times)`, () => count(game, line) >= wanted, STEP_TIMEOUT_MS);
  return game.logs.filter((l) => l.startsWith(line))[wanted - 1];
}

// --- Real gestures. The desktop page is 1280x720, so page positions are station positions. ---

async function drag(game, points, pause = 16) {
  const { mouse } = game.page;
  await mouse.move(...points[0]);
  await mouse.down();
  for (const point of points.slice(1)) {
    await mouse.move(...point);
    await wait(game, pause);
  }
  await mouse.up();
}

// Points on the line through `corners`, about 12 units apart.
function path(corners) {
  const points = [corners[0]];
  for (let i = 1; i < corners.length; i++) {
    const [[ax, ay], [bx, by]] = [corners[i - 1], corners[i]];
    const parts = Math.ceil(Math.hypot(bx - ax, by - ay) / 12);
    for (let p = 1; p <= parts; p++) points.push([ax + ((bx - ax) * p) / parts, ay + ((by - ay) * p) / parts]);
  }
  return points;
}

// Holds the mouse at `at` until `isDone`.
async function hold(game, at, isDone) {
  await game.page.mouse.move(...at);
  await game.page.mouse.down();
  await game.waitFor('the end of a hold', isDone);
  await game.page.mouse.up();
}

const add = (a, b) => [a[0] + b[0], a[1] + b[1]];

// The indices of the numbers that together make `target`, or null.
function pick(numbers, target, from = 0) {
  if (target === 0) return [];
  for (let i = from; i < numbers.length; i++) {
    const rest = numbers[i] <= target ? pick(numbers, target - numbers[i], i + 1) : null;
    if (rest) return [i, ...rest];
  }
  return null;
}

// Places all shapes (lists of [x, y]) in the free cells. Returns the cell of each shape.
function pack(shapes, cols, firstRow, rows, taken = new Set()) {
  if (shapes.length === 0) return [];
  for (let y = firstRow; y < rows; y++) {
    for (let x = 0; x < cols; x++) {
      const cells = shapes[0].map(([cx, cy]) => [cx + x, cy + y]);
      if (cells.some(([cx, cy]) => cx >= cols || cy >= rows || taken.has(`${cx},${cy}`))) continue;
      const rest = pack(shapes.slice(1), cols, firstRow, rows, new Set([...taken, ...cells.map(String)]));
      if (rest) return [[x, y], ...rest];
    }
  }
  return null;
}

// Plays each station up to its last button. finishStep() presses that one.
const PLAY = {
  async bean(game) {
    const wanted = BEANS.find((b) => b.id === game.order.bean) ?? BEANS[0];
    await clickButton(game, new RegExp(`^${wanted.name}`));
    await clickButton(game, /^Use this bean/);
  },
  async weigh(game, drink) {
    const portions = (await ask(game, 'buttons()')).filter((b) => /^\d+ g/.test(b.text));
    for (const i of pick(portions.map((b) => parseInt(b.text, 10)), drink.targets.dose_g)) {
      await game.page.mouse.click(portions[i].x, portions[i].y);
      await wait(game, 100);
    }
  },
  async grind(game, drink) {
    const beanId = game.logs.findLast((l) => l.startsWith('[Station] Bean finished')).match(/"bean_id": "(\w+)"/)[1];
    const bean = BEANS.find((b) => b.id === beanId);
    const ideal = drink.steps.includes('v60') ? bean.grind_filter : bean.grind_espresso;
    await clickButton(game, /^Test grind/);
    for (let left = ideal - await ask(game, 'station.setting'); left !== 0; left -= Math.sign(left)) {
      await clickButton(game, left > 0 ? /^Coarser/ : /^Finer/);
      await wait(game, 60);
    }
    await clickButton(game, new RegExp(`^Use setting ${ideal}`));
  },
  async distribute(game) {
    const clumps = await ask(game, 'xy(station.rules.clumps)');
    const route = await ask(game, 'station.rules.shortest_route(station.rules.clumps, station.rules.entry, station.rules.exit)');
    const finger = await ask(game, 'xy(station.basket_center() + station.HANDLE)');
    const stops = [await ask(game, 'xy(station.rules.entry)'), ...route.map((i) => clumps[i]), await ask(game, 'xy(station.rules.exit)')];
    await drag(game, path(stops.map((stop) => add(stop, finger))));
  },
  async tamp(game) {
    const level = await ask(game, 'xy(station.level_center())');
    // The bed pushes the bubble away during each press, so press in stages.
    for (const mark of [0.35, 0.7, 0.96]) {
      const back = await ask(game, 'xy(-station.rules.tilt * station.UNITS_PER_DEGREE)');
      await drag(game, path([level, add(level, back)]));
      await game.waitFor('a level tamper', async () => await ask(game, 'station.rules.tilt.length()') < 0.3);
      await hold(game, await ask(game, 'xy(station.tamper_center())'), async () => await ask(game, 'station.rules.pressure') > mark);
    }
  },
  async extract(game, drink) {
    await clickButton(game, /^Start the shot/);
    if (!game.troubled) await shotWithTrouble(game);
    await game.waitFor('the yield', async () => await ask(game, 'station.rules.yield_g') > drink.targets.yield_g - 1);
    await clickButton(game, /^Stop the shot/);
  },
  // Air near the surface up to the foam line, then a roll until the milk is hot enough.
  async steam(game) {
    const { mouse } = game.page;
    let at = [640, 360];
    await mouse.move(...at);
    await mouse.down();
    const read = () => ask(game, '[station.rules.temp_c, station.rules.foam, station.rules.target, station.rules.level(), station.rules.tip.x, station.rules.tip.y, station.JUG.size.x, station.JUG.size.y]');
    for (let [temp, foam, target, level, x, y, wide, high] = await read(); temp < 62; [temp, foam, target, level, x, y] = await read()) {
      const [goalX, goalY] = foam < target ? [0, level - 0.05] : [0.5, level - 0.2];
      at = add(at, [((goalX - x) * wide) / 2, -(goalY - y) * high]);
      await mouse.move(...at);
      await wait(game, 16);
    }
    await mouse.up();
  },
  // A heart, also for a free pour: fill the cup, hold still, pull back, push forward fast.
  async latte_art(game) {
    assert(['', 'heart'].includes(game.order.art), `no player for the pattern ${game.order.art}`);
    const { mouse } = game.page;
    const [cx, cy] = await ask(game, 'xy(station.finger_for(xy_at(0, 0)))');
    const cup = await ask(game, 'station.CUP');
    await mouse.move(cx, cy);
    await mouse.down();
    await game.waitFor('the foam to stay on top', async () => await ask(game, 'station.fill()') > 0.58);
    await wait(game, 3500);
    for (const [from, to, ms] of [[0, -0.6, 350], [-0.6, 0.85, 700]]) {
      for (const started = Date.now(); Date.now() - started < ms;) {
        await mouse.move(cx, cy + (from + ((to - from) * (Date.now() - started)) / ms) * cup);
        await wait(game, 8);
      }
    }
    await mouse.up();
    await wait(game, 300);
  },
  async v60(game) {
    const { mouse } = game.page;
    const [cx, cy] = await ask(game, 'xy(station.finger_at(xy_at(0, 0)))');
    const [ex] = await ask(game, 'xy(station.finger_at(xy_at(1, 0)))');
    for (const mark of await ask(game, 'station.marks')) {
      await mouse.move(cx, cy);
      await mouse.down();
      // A spiral out and back at a constant speed.
      for (let angle = 0, travel = 0, last = Date.now(); await ask(game, 'station.brew.water_g') < mark - 3;) {
        const seconds = Math.min((Date.now() - last) / 1000, 0.1);
        last = Date.now();
        const out = 0.1 + 0.9 * (1 - Math.abs(1 - ((travel / 0.9) % 2)));
        angle += (2.4 * seconds) / Math.max(out * 0.88, 0.15);
        travel += (0.045 * 2.4 * seconds) / out;
        const radius = out * 0.88 * (ex - cx);
        await mouse.move(cx + Math.cos(angle) * radius, cy + Math.sin(angle) * radius);
      }
      await mouse.up();
      await game.waitFor('the water to drain', async () => await ask(game, 'station.brew.level_g') < 10);
    }
  },
  async ice(game) {
    const pieces = [...Array(await ask(game, 'station.rules.pieces.size()')).keys()];
    const shapes = [];
    for (const i of pieces) shapes.push(await ask(game, `xy(station.rules.pieces[${i}].cells)`));
    const cells = pack(shapes, await ask(game, 'station.rules.COLS'), await ask(game, 'station.rules.LINE_ROW'), await ask(game, 'station.rules.ROWS'));
    const stage = await ask(game, 'xy(station._stage.position)');
    for (const i of pieces) {
      const from = add(stage, await ask(game, `xy(station.slot_rect(${i}).get_center())`));
      const [x, y] = cells[i];
      const to = await ask(game, `xy(station.GRID_AT + (xy_at(${x}, ${y}) + station.rules.pieces[${i}].size / 2.0) * station.CELL - station._pieces[${i}].lift())`);
      await drag(game, path([from, add(stage, to)]), 8);
      await wait(game, 200);
    }
  },
  async build(game, drink) {
    const stage = await ask(game, 'xy(station._stage.position)');
    const zone = add(stage, await ask(game, 'xy(station.POUR_ZONE.get_center())'));
    for (const layer of drink.layers) {
      const jug = add(stage, await ask(game, `xy(station.jug_rect("${layer}").get_center())`));
      await game.page.mouse.click(...jug);
      await wait(game, 200);
      await hold(game, zone, async () => await ask(game, 'station.rules.level() >= station.rules.mark_level(0.96)'));
      await wait(game, 400);
    }
  },
};

// In the middle of a shot: the recipe book, a rotation and a focus loss. No time passes in the shot.
async function shotWithTrouble(game) {
  game.troubled = true;
  const { page } = game;
  const canvas = page.locator('canvas');
  await game.waitFor('the first drops', async () => await ask(game, 'station.rules.yield_g') > 0);
  const troubles = {
    'recipe book': [() => clickButton(game, /^Recipe book/), () => clickButton(game, /^Close/)],
    rotation: [() => page.setViewportSize({ width: 720, height: 1280 }), () => page.setViewportSize(DESKTOP.viewport)],
    'focus loss': [() => canvas.evaluate((c) => c.blur()), () => canvas.evaluate((c) => c.focus())],
  };
  for (const [name, [start, end]] of Object.entries(troubles)) {
    await start();
    await wait(game, 300);
    const before = await ask(game, 'counter.get_node("%DrinkFlow")._screen.rules.seconds');
    await wait(game, 700);
    if (name === 'recipe book') await game.page.screenshot({ path: join(shotDir, 'mouse', 'recipe-book.png') });
    const after = await ask(game, 'counter.get_node("%DrinkFlow")._screen.rules.seconds');
    assert(before > 0 && after === before, `the shot runs on in a ${name}: ${before} s, then ${after} s`);
    await end();
    await game.waitFor(`the shot after a ${name}`, async () => await ask(game, 'station.rules.seconds') > after);
  }
}

// One finger rests on "Make it", a second one opens the recipe book and closes it.
async function restingFinger(game) {
  const scale = PHONE.viewport.height / 720;
  const at = async (pattern) => { const b = await findButton(game, pattern); return [b.x * scale, b.y * scale]; };
  const [first, second] = [touchId + 1, touchId + 2];
  touchId += 7919;
  const make = await at(/^Make it/);
  const book = await at(/^Recipe book/);
  await game.touch('touchStart', [...make, first]);
  await wait(game, 60);
  await game.touch('touchStart', [...make, first], [...book, second]);
  await wait(game, 60);
  // With a list, Chrome lifts only these fingers.
  await game.touch('touchEnd', [...book, second]);
  await game.waitFor('the recipe book', () => findButton(game, /^Next page|^>/));
  await game.touch('touchEnd');
  await wait(game, 200);
  await tapButton(game, /^Close/);
  await game.waitFor('the counter', () => findButton(game, /^Make it/));
  assert(count(game, '[Flow] start') === 0, 'the resting finger pressed "Make it"');
}

// Presses what a player presses at the end of a step ("Done", then "Continue"), until it ends.
async function finishStep(game, isDone) {
  await game.waitFor('the end of the step', async () => {
    if (isDone()) return true;
    const button = await findButton(game, /^(Done|Continue)/);
    if (button) await game.page.mouse.click(button.x, button.y);
    await wait(game, 250);
    return isDone();
  }, STEP_TIMEOUT_MS);
}

// --- The passes ---

let touchId = 1834729;

// One tap or key press on the only answer: the Assist button, the milk of the order, "Make it".
const ANSWER = {
  mouse: (game, pattern) => clickButton(game, pattern),
  keys: (game) => game.page.keyboard.press('Enter'),
  touch: (game, pattern) => tapButton(game, pattern),
};

async function tapButton(game, pattern) {
  const button = await waitForButton(game, pattern);
  const scale = PHONE.viewport.height / 720;
  touchId += 7919;
  await game.touch('touchStart', [button.x * scale, button.y * scale, touchId]);
  await wait(game, 60);
  await game.touch('touchEnd');
}

// From the order of a customer to the result. Returns the results for the report.
async function serveCustomer(game, pass, drink, number, shot) {
  const answer = async (caption) => {
    // The key goes to the button with the focus, which is disabled while something moves.
    await game.waitFor(`the button ${caption}`, () => findButton(game, caption));
    await ANSWER[pass](game, caption);
  };
  const words = await waitForCount(game, '[Counter] order ', number);
  assert(words.startsWith(`[Counter] order ${drink.id}: `), `expected an order for ${drink.id}, got "${words}"`);
  const [bean, milk, art] = await ask(game, '[counter.order().bean_id, counter.order().milk_id, counter.order().art]');
  game.order = { bean, milk, art };
  const milkName = new RegExp(`^${MILKS.find((m) => m.id === milk)?.name}`);
  await wait(game, 200);
  await shot(`${drink.id}-order`);
  if (pass === 'touch' && number === 1) await restingFinger(game);
  await answer(/^Make it/);
  const screens = [...drink.steps];
  if (drink.uses_milk) screens.splice(screens.findIndex((s) => s === 'steam' || s === 'build'), 0, 'milk');
  const qualities = [];
  for (const step of screens) {
    const ready = await waitForCount(game, '[Flow] ready ', ++game.screens);
    assert(ready === `[Flow] ready ${step}`, `expected the step ${step}, got "${ready}"`);
    const done = () => count(game, '[Flow] done ') > game.done;
    if (pass !== 'mouse') {
      await shot(`${drink.id}-${step}`);
      await ANSWER[pass](game, step === 'milk' ? milkName : /^Do this step for me/);
    } else if (step === 'milk') {
      await shot(`${drink.id}-${step}`);
      await clickButton(game, milkName);
    } else {
      assert(PLAY[step], `no player for the step ${step}`);
      await PLAY[step](game, drink);
      await shot(`${drink.id}-${step}`);
      await finishStep(game, done);
    }
    if (step === 'milk') continue;
    await game.waitFor(`the end of ${step}`, done, STEP_TIMEOUT_MS);
    const quality = Number(game.logs.filter((l) => l.startsWith('[Flow] done '))[game.done++].split(' ')[3]);
    qualities.push(`${step} ${quality.toFixed(2)}`);
    if (pass === 'mouse') assert(quality >= MIN_MOUSE_QUALITY, `${step} has only quality ${quality}: did the gestures arrive?`);
    else assert(quality === ASSIST_QUALITY, `Assist gave ${step} the quality ${quality}`);
  }
  await waitForCount(game, '[Counter] ready to serve', number);
  await wait(game, 200);
  await shot(`${drink.id}-serve`);
  await answer(/^Serve/);
  const result = await waitForCount(game, '[Counter] result ', number);
  await wait(game, 200);
  await shot(`${drink.id}-result`);
  assert(result.startsWith(`[Counter] result ${drink.id}, `) && result.includes('complete true, matches true'), `wrong result: ${result}`);
  return `${result.slice('[Counter] result '.length)}${pass === 'mouse' ? ` (${qualities.join(', ')})` : ''}`;
}

async function runPass(site, pass) {
  const started = Date.now();
  let game;
  await mkdir(join(shotDir, pass), { recursive: true });
  try {
    game = await openGame(site, pass === 'touch' ? PHONE : DESKTOP);
    Object.assign(game, { screens: 0, done: 0, shots: 0 });
    const shot = (name) => game.page.screenshot({ path: join(shotDir, pass, `${String(++game.shots).padStart(2, '0')}-${name}.png`) });
    if (pass === 'keys') {
      // Settings, Assist on, back, and up to Start.
      for (const key of ['ArrowDown', 'Enter', 'Enter', 'Escape', 'ArrowUp']) {
        await game.page.keyboard.press(key);
        await wait(game, 100);
      }
    } else if (pass === 'touch') {
      for (const pattern of [/^Settings/, /^Assist/, /^Back/]) await tapButton(game, pattern);
    }
    if (pass !== 'mouse') await game.waitFor('Assist on', () => count(game, '[Settings] assist true') === 1);
    await ask(game, `counter.set("shop_seed", ${SHOP_SEED})`);
    for (const [index, drink] of DRINKS.entries()) {
      const drinkStarted = Date.now();
      await ANSWER[pass](game, index === 0 ? /^Start$/ : /^Next customer/);
      const report = await serveCustomer(game, pass, drink, index + 1, shot);
      assert(game.problems.length === 0, 'errors in the browser');
      console.log(`e2e ${pass}: ${report} [${((Date.now() - drinkStarted) / 1000).toFixed(0)} s]`);
    }
    console.log(`e2e ${pass}: OK, ${DRINKS.length} drinks in ${((Date.now() - started) / 1000).toFixed(0)} s`);
    return true;
  } catch (error) {
    console.error(`FAIL e2e ${pass}: ${error.message}`);
    for (const line of [...(game?.problems ?? []), ...(game?.logs.slice(-8) ?? [])]) console.error(`  ${line}`);
    await game?.page.screenshot({ path: join(shotDir, pass, 'failed.png') }).catch(() => {});
    return false;
  } finally {
    await game?.context.close();
  }
}

const [dir = join(root, 'build', 'web_debug'), ...wanted] = process.argv.slice(2);
await rm(shotDir, { recursive: true, force: true });
// Real gestures need a real frame rate, and software drawing takes three times as long.
const site = await serve(dir, { gpu: process.platform === 'darwin' });
let ok = true;
try {
  for (const pass of wanted.length > 0 ? wanted : ['keys', 'touch', 'mouse']) ok = (await runPass(site, pass)) && ok;
} finally {
  await site.close();
}
process.exit(ok ? 0 : 1);
