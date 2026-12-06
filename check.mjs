// Is the recreation the same page as the original?
//
//   make check-page        (bundles first)
//   node check.mjs
//
// Serves the mirrored original (reference/original) and the recreation
// (public) itself, on 127.0.0.1, and drives headless Chrome through both
// with the same steps: the same keys, the same clicks at the same places.
// It saves paired screenshots under screenshots/ (<state>-original.png,
// <state>-recreation.png) and compares what can be compared exactly:
//
//   1. every number the page prints (table, donuts, bars, labels, the
//      verdict) at every slider position tried: equal, or the check fails;
//   2. where every block of the page is laid out (headings, paragraphs,
//      list items, table cells, drawings): to within a pixel;
//   3. the departments view, separated and combined: the same dots in the
//      same cells, each cell's dots centred at the same place and spread
//      about as far (a simulation: tolerances are stated where used);
//   4. the tooltips: the same words at the same offset from the mouse;
//   5. the recreation reports no console errors or warnings, and carries
//      none of the original's libraries.
import { createServer } from 'node:http';
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, extname, join, normalize } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const films = join(here, '../../hylograph-films/a-join-is-a-fold/node_modules');
const { default: puppeteer } = await import(pathToFileURL(join(films, 'puppeteer-core/lib/esm/puppeteer/puppeteer-core.js')));
const CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const VIEWPORT = { width: 1280, height: 900, deviceScaleFactor: 2 };
const PAGES = [
  { kind: 'original', root: join(here, 'reference/original'), port: 4205 },
  { kind: 'recreation', root: join(here, 'public'), port: 4206 },
];

// ---------------------------------------------------------------------------
// Serving
// ---------------------------------------------------------------------------

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.woff2': 'font/woff2', '.png': 'image/png' };
const serve = (root, port) => new Promise((resolve, reject) => {
  const server = createServer((request, response) => {
    const path = normalize(decodeURIComponent(new URL(request.url, 'http://x').pathname));
    try {
      const body = readFileSync(join(root, path.endsWith('/') ? join(path, 'index.html') : path));
      response.writeHead(200, { 'content-type': types[extname(path)] || 'text/html' }).end(body);
    } catch { response.writeHead(404).end(); }
  });
  server.once('error', reject).listen(port, '127.0.0.1', () => resolve(server));
});

// ---------------------------------------------------------------------------
// Reporting
// ---------------------------------------------------------------------------

const failures = [];
const expect = (ok, what) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); if (!ok) failures.push(what); };
const note = (what) => console.log(`     ${what}`);
const pause = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// The first few places where two readings differ, as text.
const differences = (a, b, path = '') => {
  if (same(a, b)) return [];
  if (a && b && typeof a === 'object' && typeof b === 'object') {
    const keys = [...new Set([...Object.keys(a), ...Object.keys(b)])];
    return keys.flatMap((key) => differences(a[key], b[key], `${path}/${key}`));
  }
  return [`${path}: original ${JSON.stringify(a)}, recreation ${JSON.stringify(b)}`];
};

// ---------------------------------------------------------------------------
// Reading a page (each of these runs inside the page, the same in both)
// ---------------------------------------------------------------------------

// Every number the illustration prints.
const readIllustration = () => {
  const numbers = (text) => (text.match(/-?\d+(\.\d+)?(e-?\d+)?/g) || []).map((n) => Math.round(Number(n) * 1e6) / 1e6);
  const ownText = (cell) => [...cell.childNodes].filter((node) => node.nodeType === 3).map((node) => node.textContent).join(' ').replace(/\s+/g, ' ').trim();
  return {
    cells: [...document.querySelectorAll('table.table tbody td')].map(ownText),
    verdict: document.querySelector('#declaration').textContent.trim(),
    donuts: [...document.querySelectorAll('[donut]')].map((donut) => ({
      gender: donut.getAttribute('gender'),
      department: donut.getAttribute('department'),
      percents: [...donut.querySelectorAll('text')].map((text) => text.textContent),
      ringed: Number(donut.querySelector('circle').style.opacity),
      slices: [...donut.querySelectorAll('path')].map((path) => path.style.fill),
    })),
    bars: [...document.querySelectorAll('[bar]')].map((bar) => ({
      measure: bar.getAttribute('measure'),
      gender: bar.getAttribute('gender'),
      program: bar.getAttribute('program'),
      width: Math.round(Number(bar.querySelectorAll('rect')[1].getAttribute('width')) * 1e6) / 1e6,
      fill: bar.querySelectorAll('rect')[1].getAttribute('fill'),
    })),
    sliders: [...document.querySelectorAll('.ui-slider')].map((slider) => ({
      gender: slider.getAttribute('gender'),
      handle: Math.round(parseFloat(slider.querySelector('.ui-slider-handle').style.left) * 1e4) / 1e4,
      filled: Math.round(parseFloat(slider.querySelector('.ui-slider-range').style.width) * 1e4) / 1e4,
      word: slider.querySelector('.slider-label').textContent,
    })),
    balls: ['.red-circles', '.blue-circles'].map((selector) => {
      const ball = document.querySelector(`[line-chart] ${selector}`);
      return { selector, cx: Math.round(Number(ball.getAttribute('cx')) * 1e6) / 1e6, cy: Math.round(Number(ball.getAttribute('cy')) * 1e6) / 1e6, fill: ball.getAttribute('fill') };
    }),
    lines: [...document.querySelectorAll('[line-chart] path.line')].map((path) => ({ at: numbers(path.getAttribute('d')), stroke: path.getAttribute('stroke'), dashes: path.getAttribute('stroke-dasharray') })),
  };
};

// The drawings that never change: their texts and their numbers.
const readFixed = () => {
  const numbers = (text) => (text.match(/-?\d+(\.\d+)?(e-?\d+)?/g) || []).map((n) => Math.round(Number(n) * 1e4) / 1e4);
  const drawing = (selector) => {
    const svg = document.querySelector(selector);
    return {
      size: [svg.getAttribute('width'), svg.getAttribute('height')].map(Number),
      texts: [...svg.querySelectorAll('text')].map((text) => text.textContent),
      circles: [...svg.querySelectorAll('circle:not(.node)')].map((circle) => ['cx', 'cy', 'r'].map((name) => Math.round(Number(circle.getAttribute(name)) * 1e4) / 1e4).concat(circle.getAttribute('fill'))),
      paths: [...svg.querySelectorAll('path')].map((path) => ({ className: path.getAttribute('class'), stroke: path.getAttribute('stroke'), fill: path.style.fill, points: numbers(path.getAttribute('d').replace(/A[^LZ]*/g, (arc) => 'A' + arc.split(/[ ,]+/).slice(-2).join(','))).map((n) => Math.abs(n) < 1e-6 ? 0 : n) })),
      ticks: [...svg.querySelectorAll('.tick')].map((tick) => numbers(tick.getAttribute('transform'))),
      bands: [...svg.querySelectorAll('rect')].map((rect) => [rect.getAttribute('width'), rect.getAttribute('height'), rect.getAttribute('fill') || rect.style.fill, rect.getAttribute('transform')].map((value) => (value === null ? null : String(value).replace(/\.0\b/g, '')))),
    };
  };
  return {
    headline: drawing('#donut-chart svg'),
    scatter: drawing('#line-chart svg'),
    departments: {
      ...drawing('svg.force-directed'),
      // The ratio labels come and go; they are read with the dots.
      texts: [...document.querySelectorAll('svg.force-directed text:not(.year-ratio):not(.combined-ratio)')].map((text) => text.textContent),
      dotRadius: Number(document.querySelector('svg.force-directed circle.node').getAttribute('r')),
    },
    words: document.querySelector('.container').innerText.replace(/\s+/g, ' ').trim(),
    links: [...document.querySelectorAll('.container a[href^="http"]')].map((link) => [link.textContent, link.getAttribute('href')]),
  };
};

// Where each block of the page is.
const readLayout = () => {
  const selector = '.title h1, .title p, .container h4, .container h3, .row p, .row li, .row blockquote, .row small, .row svg, .row th, .row td, .combine-button, .ui-slider, .ui-slider-handle, .slider-label';
  return [...document.querySelectorAll(selector)].map((element) => {
    const box = element.getBoundingClientRect();
    return { what: `${element.tagName.toLowerCase()} "${(element.textContent || '').trim().slice(0, 28)}"`, left: box.left + scrollX, top: box.top + scrollY, width: box.width, height: box.height };
  });
};

// The dots of the departments view, cell by cell, and its labels.
const readDepartments = () => {
  const cells = {};
  const rows = {};
  for (const row of ['women', 'men']) {
    const all = [];
    for (const column of ['a', 'b', 'c', 'd', 'e', 'f']) {
      const dots = [...document.querySelectorAll(`svg.force-directed .node.row-${row}.col-${column}:not(.foci)`)].map((dot) => ({ x: Number(dot.getAttribute('cx')), y: Number(dot.getAttribute('cy')), accepted: dot.classList.contains('num'), fill: dot.style.fill, r: Number(dot.getAttribute('r')) }));
      all.push(...dots);
      const x = dots.reduce((sum, dot) => sum + dot.x, 0) / dots.length;
      const y = dots.reduce((sum, dot) => sum + dot.y, 0) / dots.length;
      const focus = document.querySelector(`svg.force-directed .node.row-${row}.col-${column}.foci-0`);
      cells[`${row}-${column}`] = {
        dots: dots.length,
        accepted: dots.filter((dot) => dot.accepted).length,
        blue: dots.filter((dot) => dot.fill === 'rgb(52, 152, 219)').length,
        red: dots.filter((dot) => dot.fill === 'rgb(231, 76, 60)').length,
        radii: [...new Set(dots.map((dot) => dot.r))],
        x, y,
        spread: Math.max(...dots.map((dot) => Math.hypot(dot.x - x, dot.y - y))),
        focus: [Number(focus.getAttribute('cx')), Number(focus.getAttribute('cy'))],
      };
    }
    const mean = (dots, key) => dots.reduce((sum, dot) => sum + dot[key], 0) / dots.length;
    const x = mean(all, 'x');
    const y = mean(all, 'y');
    const accepted = all.filter((dot) => dot.accepted);
    const rejected = all.filter((dot) => !dot.accepted);
    rows[row] = { dots: all.length, x, y, spread: Math.max(...all.map((dot) => Math.hypot(dot.x - x, dot.y - y))), acceptedX: mean(accepted, 'x'), rejectedX: mean(rejected, 'x'), acceptedY: mean(accepted, 'y'), rejectedY: mean(rejected, 'y') };
  }
  const labels = (selector) => [...document.querySelectorAll(selector)].map((label) => ({ text: label.textContent, weight: label.style.fontWeight, opacity: Number(label.style.opacity), x: Number(label.getAttribute('x')), y: Number(label.getAttribute('y')) }));
  return { cells, rows, yearRatios: labels('text.year-ratio'), combinedRatios: labels('text.combined-ratio'), button: document.querySelector('.combine-button').textContent.trim() };
};

const readTooltip = () => {
  const tooltip = document.querySelector('.custom-tooltip');
  const box = tooltip.getBoundingClientRect();
  return {
    words: [...tooltip.querySelectorAll('td')].map((cell) => cell.textContent.trim()),
    colours: [...tooltip.querySelectorAll('td, tr')].map((cell) => cell.style.backgroundColor).filter((colour) => colour),
    opacity: Number(getComputedStyle(tooltip).opacity),
    left: box.left + scrollX, top: box.top + scrollY, width: box.width, height: box.height,
  };
};

// Installed before the page's own scripts: every animation frame, where the dots of the departments view
// are. Time runs from the first frame in which there are dots (and, later, from each press of the button).
// Per sample and per row: the mean x and y of its accepted dots and of its rejected dots, how far its dots
// are spread about their mean (root mean square, px), and how far a dot moved since the frame before, on
// average (px: how lively the frame is).
const sampler = () => {
  window.__samples = [];
  window.__since = null;
  const before = {};
  const sample = () => {
    requestAnimationFrame(sample);
    if (!document.querySelector('svg.force-directed .node.row-men:not(.foci)')) return;
    if (window.__since === null) window.__since = performance.now();
    const mean = (values) => values.reduce((sum, value) => sum + value, 0) / values.length;
    const reading = { at: performance.now() - window.__since };
    for (const row of ['women', 'men']) {
      const dots = [...document.querySelectorAll(`svg.force-directed .node.row-${row}:not(.foci)`)].map((dot) => ({ x: Number(dot.getAttribute('cx')), y: Number(dot.getAttribute('cy')), accepted: dot.classList.contains('num') }));
      const accepted = dots.filter((dot) => dot.accepted);
      const rejected = dots.filter((dot) => !dot.accepted);
      const x = mean(dots.map((dot) => dot.x));
      const y = mean(dots.map((dot) => dot.y));
      reading[row] = {
        acceptedX: mean(accepted.map((dot) => dot.x)), rejectedX: mean(rejected.map((dot) => dot.x)),
        acceptedY: mean(accepted.map((dot) => dot.y)), rejectedY: mean(rejected.map((dot) => dot.y)),
        spread: Math.sqrt(mean(dots.map((dot) => (dot.x - x) ** 2 + (dot.y - y) ** 2))),
        moved: before[row] ? mean(dots.map((dot, i) => Math.hypot(dot.x - before[row][i].x, dot.y - before[row][i].y))) : 0,
      };
      before[row] = dots;
    }
    window.__samples.push(reading);
  };
  requestAnimationFrame(sample);
};

// When the move is photographed, in milliseconds after its labels begin to fade.
const MOVE_FRAMES = [100, 350, 450, 550, 650, 750, 850, 1000, 1300, 1600, 2200, 3800];

// ---------------------------------------------------------------------------
// Driving a page
// ---------------------------------------------------------------------------

const run = async (browser, { kind, port }) => {
  const problems = [];
  const page = await browser.newPage();
  await page.setViewport(VIEWPORT);
  // Nothing leaves the machine but the request for the original's web font.
  await page.setRequestInterception(true);
  page.on('request', (request) => {
    const host = new URL(request.url()).hostname;
    if (host === '127.0.0.1' || host.endsWith('googleapis.com') || host.endsWith('gstatic.com') || request.url().startsWith('data:')) request.continue();
    else request.abort();
  });
  page.on('pageerror', (error) => problems.push(`error: ${error}`));
  page.on('console', (message) => { if (message.type() === 'error' || message.type() === 'warn') problems.push(`${message.type()}: ${message.text()}`); });
  const shot = async (state, selector, padding = 12) => {
    const path = join(here, 'screenshots', `${state}-${kind}.png`);
    if (!selector) return page.screenshot({ path, fullPage: true });
    const box = await page.$eval(selector, (element) => { const b = element.getBoundingClientRect(); return { x: b.left + scrollX, y: b.top + scrollY, width: b.width, height: b.height }; });
    return page.screenshot({ path, clip: { x: Math.max(0, box.x - padding), y: Math.max(0, box.y - padding), width: box.width + 2 * padding, height: box.height + 2 * padding } });
  };
  const result = { kind, problems, illustration: {}, departments: {}, tooltips: {}, motion: {} };

  await page.evaluateOnNewDocument(sampler);
  await page.goto(`http://127.0.0.1:${port}/`, { waitUntil: 'load' });
  await page.waitForSelector('svg.force-directed circle.node');
  await page.evaluate(() => document.fonts.ready);
  result.globals = await page.evaluate(() => ['d3', 'angular', 'jQuery', '$', '_'].filter((name) => name in window));
  result.scripts = await page.evaluate(() => [...document.scripts].map((script) => script.getAttribute('src')).filter((src) => src));
  result.sheets = await page.evaluate(() => [...document.querySelectorAll('link[rel=stylesheet]')].map((link) => link.getAttribute('href')));

  // The page as it loads, with the departments view settled (a start cools in about five seconds).
  await pause(7000);
  const opening = await page.evaluate(() => { const taken = window.__samples; window.__samples = []; return taken; });
  result.fixed = await page.evaluate(readFixed);
  result.layout = await page.evaluate(readLayout);
  result.departments.separated = await page.evaluate(readDepartments);
  result.illustration.default = await page.evaluate(readIllustration);
  await shot('01-page-on-load');
  await shot('02-headline-donuts', '#donut-chart svg');
  await shot('03-scatter-plot', '#line-chart svg');
  await shot('04-departments-separated', '.force-directed-container');
  await shot('05-illustration-chart-and-sliders', '[line-chart]', 40);
  await shot('06-table', 'table.table');
  await shot('07-opening-words', '.row:has(#donut-chart)');
  await shot('08-closing-words', '.row:has(> .col-lg-6 ul)');
  await shot('09-title', '.title', 30);

  // The sliders. The illustration (chart, sliders and table) is one row of the page.
  const illustrationRow = '.row:has([line-chart])';
  const handle = (gender) => `.ui-slider.${gender} .ui-slider-handle`;
  const key = async (gender, name, times = 1) => {
    await page.focus(handle(gender));
    for (let i = 0; i < times; i++) await page.keyboard.press(name);
    await pause(350); // the bars take 100 ms
  };
  const clickTrack = async (gender, along) => {
    const box = await page.$eval(`.ui-slider.${gender}`, (slider) => { const b = slider.getBoundingClientRect(); return { x: b.left, y: b.top, width: b.width, height: b.height }; });
    await page.mouse.click(box.x + box.width * along, box.y + box.height / 2);
    await pause(350);
  };
  const reading = async (name, screenshot) => {
    result.illustration[name] = await page.evaluate(readIllustration);
    if (screenshot) await shot(screenshot, illustrationRow);
  };
  await shot('10-sliders-default', illustrationRow);
  await key('female', 'Home'); await reading('women 1 (Home), men 40', '11-women-slider-minimum');
  await key('female', 'End'); await reading('women 100 (End), men 40', '12-women-slider-maximum');
  await key('female', 'PageDown', 2); await reading('women 60 (two PageDowns from 100), men 40');
  await key('male', 'Home'); await reading('women 60, men 1 (Home)', '13-men-slider-minimum');
  await key('male', 'End'); await reading('women 60, men 100 (End)', '14-men-slider-maximum');
  await key('female', 'Home'); await reading('women 1, men 100: the paradox', '15-paradox');
  await key('male', 'ArrowLeft', 7); await reading('women 1, men 93 (seven ArrowLefts)');
  await key('female', 'ArrowUp', 3); await key('female', 'ArrowDown', 1); await reading('women 3 (three Ups, one Down), men 93');
  await key('male', 'PageDown', 1); await key('female', 'PageUp', 1); await reading('women 23 (PageUp), men 73 (PageDown)');
  for (const along of [0.031, 0.25, 0.5, 0.777, 0.999]) {
    await clickTrack('female', along);
    await clickTrack('male', 1 - along);
    await reading(`track clicked ${along} along for women, ${1 - along} for men`);
  }
  // A drag: take the women's handle by its middle and carry it 60 px right, then 500 px left.
  const grip = await page.$eval(handle('female'), (element) => { const b = element.getBoundingClientRect(); return { x: b.left + b.width / 2 + 3, y: b.top + b.height / 2 }; });
  await page.mouse.move(grip.x, grip.y); await page.mouse.down();
  await page.mouse.move(grip.x + 30, grip.y + 5, { steps: 4 }); await page.mouse.move(grip.x + 60, grip.y + 40, { steps: 4 });
  await pause(350); await reading('women dragged 60 px right');
  await page.mouse.move(grip.x - 500, grip.y, { steps: 6 }); await page.mouse.up();
  await pause(350); await reading('women dragged off the left end');
  // Back to how the page opens.
  await key('female', 'Home'); await key('female', 'ArrowRight', 59);
  await key('male', 'Home'); await key('male', 'ArrowRight', 39);
  await reading('back to women 60, men 40');

  // The tooltips. Each is read with the mouse at rest over its thing.
  const hover = async (name, atX, atY, screenshot, alsoRead) => {
    const x = Math.round(atX);
    const y = Math.round(atY);
    await page.mouse.move(x - 3, y - 2); await page.mouse.move(x - 1, y - 1); await page.mouse.move(x, y);
    await pause(400);
    const tooltip = await page.evaluate(readTooltip);
    if (alsoRead) await alsoRead();
    const scroll = await page.evaluate(() => ({ x: scrollX, y: scrollY }));
    result.tooltips[name] = { ...tooltip, offset: [Math.round(tooltip.left - (x + scroll.x)), Math.round(tooltip.top - (y + scroll.y))] };
    if (screenshot) {
      const path = join(here, 'screenshots', `${screenshot}-${kind}.png`);
      // Within the window as it stands: a capture beyond it scrolls the page under the mouse, which the page notices.
      await page.screenshot({ path, clip: { x: Math.max(0, x + scroll.x - 170), y: Math.max(0, y + scroll.y - 150), width: 400, height: 260 }, captureBeyondViewport: false });
    }
  };
  const middle = (selector) => page.$eval(selector, (element) => { element.scrollIntoView({ block: 'center' }); const b = element.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + b.height / 2 }; });
  await page.evaluate(() => scrollTo(0, 0));
  const donut = await page.$eval('#donut-chart svg', (svg) => { const b = svg.getBoundingClientRect(); return { x: b.left, y: b.top }; });
  // Middle of the men's donut is (70, 70); its ring runs from 40 to 60. A point at three o'clock is in the rejected slice.
  await hover('a slice of the head donuts (men, rejected)', donut.x + 70 + 50, donut.y + 70 - 5, '20-tooltip-donut-slice', async () => {
    result.sliceOutlineUnderMouse = await page.$eval('#donut-chart .arc path', (path) => [path.getAttribute('stroke'), path.getAttribute('stroke-width')]);
  });
  await hover('a slice of the head donuts (women, accepted)', donut.x + 280 - 50, donut.y + 70 - 5);
  const point = await middle('#line-chart .g-blue-circles circle:nth-child(2)');
  await hover('a point of the scatter plot (2, 7)', point.x, point.y, '21-tooltip-scatter-point', async () => {
    result.pointUnderMouse = await page.$eval('#line-chart .g-blue-circles circle:nth-child(2)', (circle) => [circle.getAttribute('stroke'), circle.getAttribute('stroke-width')]);
  });
  const other = await middle('#line-chart .g-red-circles circle:nth-child(4)');
  await hover('a point of the scatter plot (11, 4)', other.x, other.y);
  result.pointAfterMouse = await page.$eval('#line-chart .g-blue-circles circle:nth-child(2)', (circle) => [circle.getAttribute('stroke'), circle.getAttribute('stroke-width')]);
  await page.mouse.move(5, 5); await pause(300);
  result.pointsAfterMouse = await page.$$eval('#line-chart circle', (circles) => circles.map((circle) => [circle.getAttribute('stroke'), String(parseFloat(circle.getAttribute('stroke-width') || '1'))]));
  await shot('22-scatter-plot-after-hovering', '#line-chart svg');
  for (const [name, selector, screenshot] of [
    ['an accepted dot (women, C)', 'svg.force-directed .node.row-women.col-c.num', '23-tooltip-applicant'],
    ['a rejected dot (men, F)', 'svg.force-directed .node.row-men.col-f.denom', null],
  ]) {
    const dot = await middle(selector);
    let dotRadius;
    await hover(name, dot.x, dot.y, screenshot, async () => { dotRadius = await page.$eval(selector, (circle) => Number(circle.getAttribute('r'))); });
    result.tooltips[name].dotRadius = dotRadius;
  }
  await page.mouse.move(5, 5);
  await pause(500);
  result.tooltips.afterLeaving = { opacity: (await page.evaluate(readTooltip)).opacity, dotRadius: await page.$eval('svg.force-directed .node.row-men.col-f.denom', (circle) => Number(circle.getAttribute('r'))) };

  // THE MOVE. Combine, and separate again: first measured (every frame sampled, nothing else going on),
  // then filmed (a frame at each of twelve set times after the press).
  await page.$eval('.force-directed-container', (element) => element.scrollIntoView({ block: 'center' }));
  await page.mouse.move(5, 5);
  const press = async () => {
    await page.evaluate(() => { window.__samples = []; window.__since = performance.now(); });
    const started = Date.now();
    await page.click('.combine-button');
    const wordAtOnce = await page.$eval('.combine-button', (button) => button.textContent.trim());
    return { started, wordAtOnce };
  };
  const samples = () => page.evaluate(() => { const taken = window.__samples; window.__samples = []; return taken; });
  result.motion.opening = opening;

  const combining = await press();
  await page.waitForFunction(() => document.querySelectorAll('text.combined-ratio').length === 2, { timeout: 20000 });
  result.departments.combineTook = Date.now() - combining.started;
  result.departments.combineWordAtOnce = combining.wordAtOnce;
  await pause(8000 - (Date.now() - combining.started));
  result.motion.combine = await samples();
  result.departments.combined = await page.evaluate(readDepartments);
  await shot('31-departments-combined', '.force-directed-container');

  const separating = await press();
  await page.waitForFunction(() => document.querySelectorAll('text.year-ratio').length === 12, { timeout: 20000 });
  result.departments.separateTook = Date.now() - separating.started;
  result.departments.separateWordAtOnce = separating.wordAtOnce;
  await pause(8000 - (Date.now() - separating.started));
  result.motion.separate = await samples();
  result.departments.separatedAgain = await page.evaluate(readDepartments);
  await shot('32-departments-separated-again', '.force-directed-container');

  // The original looks for a press only ten times a second, so its move begins up to 100 ms after one. To
  // photograph both pages at the same moments OF THE MOVE, the clock starts when the labels begin to fade,
  // which is the first thing a move does (the foci set off 250 ms after that).
  const film = async (name, times) => {
    const box = await page.$eval('.force-directed-container', (element) => { const b = element.getBoundingClientRect(); return { x: b.left + scrollX, y: b.top + scrollY, width: b.width, height: b.height }; });
    const pressed = Date.now();
    await page.click('.combine-button');
    await page.waitForFunction(() => [...document.querySelectorAll('text.year-ratio, text.combined-ratio')].some((label) => Number(label.style.opacity) < 1), { polling: 'raf', timeout: 5000 });
    const started = Date.now();
    const taken = [];
    for (const time of times) {
      await pause(time - (Date.now() - started));
      const at = Date.now() - started;
      await page.screenshot({ path: join(here, 'screenshots', `${name}-${String(time).padStart(4, '0')}ms-${kind}.png`), clip: box, captureBeyondViewport: false });
      taken.push(at);
    }
    await pause(8000 - (Date.now() - started));
    return { taken, fadeBegan: started - pressed };
  };
  result.filmed = {
    combine: await film('40-move-combine', MOVE_FRAMES),
    separate: await film('41-move-separate', MOVE_FRAMES),
  };
  await page.close();
  return result;
};

// ---------------------------------------------------------------------------
// The check
// ---------------------------------------------------------------------------

mkdirSync(join(here, 'screenshots'), { recursive: true });
const servers = await Promise.all(PAGES.map(({ root, port }) => serve(root, port)));
const browser = await puppeteer.launch({ executablePath: CHROME, headless: true });
try {
  // One after the other: each page then has the machine to itself, as a reader's would.
  const original = await run(browser, PAGES[0]);
  const recreation = await run(browser, PAGES[1]);

  console.log('\n-- The words and the fixed drawings');
  const badge = await (async () => { const page = await browser.newPage(); await page.goto(`http://127.0.0.1:${PAGES[1].port}/`); await page.waitForSelector('.tribute'); const words = await page.$eval('.tribute', (element) => element.innerText.replace(/\s+/g, ' ').trim()); await page.close(); return words; })();
  const withoutBadge = recreation.fixed.words.replace(badge, '').trim();
  const withoutTweet = original.fixed.words.replace(/^Tweet\s*/, '').trim();
  expect(withoutBadge === withoutTweet, `the words are the original's, all ${withoutTweet.length} characters of them (the recreation's credit and the original's Tweet button set aside)`);
  if (withoutBadge !== withoutTweet) { let i = 0; while (withoutBadge[i] === withoutTweet[i]) i++; note(`first difference at ${i}: original "${withoutTweet.slice(i - 20, i + 40)}", recreation "${withoutBadge.slice(i - 20, i + 40)}"`); }
  const originalLinks = original.fixed.links.filter(([, href]) => !href.includes('twitter.com/share'));
  const recreationLinks = recreation.fixed.links.filter(([words]) => !badge.includes(words) || originalLinks.some(([w]) => w === words));
  expect(same(originalLinks, recreationLinks), `the same ${originalLinks.length} links to the same addresses`);
  for (const drawing of ['headline', 'scatter', 'departments']) {
    const found = differences(original.fixed[drawing], recreation.fixed[drawing]);
    expect(found.length === 0, `${drawing}: the same texts, ticks, lines, circles and bands`);
    found.slice(0, 6).forEach(note);
  }

  console.log('\n-- Where everything is on the page (at load, 1280 wide)');
  expect(original.layout.length === recreation.layout.length, `the same ${original.layout.length} blocks (headings, paragraphs, list items, cells, drawings, sliders)`);
  // TOLERANCE: one CSS pixel, each way, for each block's left, top, width and height.
  const moved = original.layout.map((box, i) => ({ box, other: recreation.layout[i] || {}, })).map(({ box, other }) => ({ what: box.what, by: Math.max(...['left', 'top', 'width', 'height'].map((side) => Math.abs(box[side] - other[side]))) })).filter(({ by }) => !(by <= 1));
  const furthest = Math.max(0, ...original.layout.map((box, i) => Math.max(...['left', 'top', 'width', 'height'].map((side) => Math.abs(box[side] - (recreation.layout[i] || {})[side])))));
  expect(moved.length === 0, `every block is where the original has it, to within a pixel (the furthest is ${furthest.toFixed(2)} px off)`);
  moved.slice(0, 12).forEach(({ what, by }) => note(`${what}: ${by.toFixed(2)} px`));

  console.log('\n-- The numbers, at every slider position tried');
  for (const name of Object.keys(original.illustration)) {
    const found = differences(original.illustration[name], recreation.illustration[name]);
    const reading = original.illustration[name];
    expect(found.length === 0, `${name}: sliders ${reading.sliders.map((s) => `${s.word} ${s.handle}%`).join(', ')}; "${reading.verdict}"; cells ${reading.cells.filter((c) => /\d/.test(c)).join(' ')}; donuts ${reading.donuts.map((d) => d.percents.join('/')).join(' ')}`);
    found.slice(0, 8).forEach(note);
  }

  console.log('\n-- The departments view');
  const arrangement = (state, title) => {
    const a = original.departments[state];
    const b = recreation.departments[state];
    const counts = (reading) => Object.fromEntries(Object.entries(reading.cells).map(([cell, v]) => [cell, [v.dots, v.accepted, v.blue, v.red, v.radii]]));
    expect(same(counts(a), counts(b)), `${title}: the same dots in every cell (how many, how many accepted, how many of each colour, what size)`);
    differences(counts(a), counts(b)).slice(0, 6).forEach(note);
    expect(same(Object.values(a.cells).map((v) => v.focus), Object.values(b.cells).map((v) => v.focus)), `${title}: every focus is where the original's is`);
    const labels = (reading) => [reading.yearRatios, reading.combinedRatios].map((set) => set.map((label) => [label.text, label.weight, label.opacity]));
    expect(same(labels(a), labels(b)), `${title}: the same labels, the same ones bold: ${[...a.yearRatios, ...a.combinedRatios].map((label) => label.weight === 'bold' ? `*${label.text}*` : label.text).join(' ')}`);
    differences(labels(a), labels(b)).slice(0, 6).forEach(note);
    expect(a.button === b.button, `${title}: the button says "${a.button}"`);
    return { a, b };
  };
  const cellsAgree = (state, title) => {
    const { a, b } = arrangement(state, title);
    // TOLERANCES (a simulation with random starts: two runs of the ORIGINAL differ by about this much too).
    // Centre of a cell's dots: within 4 px. How far its furthest dot is from that centre: within 25% or 3 px.
    const rows = Object.keys(a.cells).map((cell) => {
      const centre = Math.hypot(a.cells[cell].x - b.cells[cell].x, a.cells[cell].y - b.cells[cell].y);
      return { cell, centre, spreadOriginal: a.cells[cell].spread, spreadRecreation: b.cells[cell].spread };
    });
    const off = rows.filter((row) => row.centre > 4 || (Math.abs(row.spreadOriginal - row.spreadRecreation) > 3 && Math.abs(row.spreadOriginal / row.spreadRecreation - 1) > 0.25));
    expect(off.length === 0, `${title}: each cell's dots are centred where the original's are (the furthest apart: ${Math.max(...rows.map((row) => row.centre)).toFixed(1)} px) and spread as far`);
    note(`spread, original / recreation, px: ${rows.map((row) => `${row.cell} ${row.spreadOriginal.toFixed(1)}/${row.spreadRecreation.toFixed(1)}`).join('  ')}`);
    off.forEach((row) => note(`OFF ${JSON.stringify(row)}`));
    // TOLERANCE: a label is placed by where the dots were at one moment: within 8 px.
    const labelsOff = a.yearRatios.map((label, i) => Math.hypot(label.x - b.yearRatios[i].x, label.y - b.yearRatios[i].y));
    expect(labelsOff.every((distance) => distance <= 8), `${title}: each label is within 8 px of the original's (the furthest: ${Math.max(...labelsOff).toFixed(1)} px)`);
  };
  cellsAgree('separated', 'separated, at load');
  {
    const { a, b } = arrangement('combined', 'combined');
    for (const row of ['women', 'men']) {
      const o = a.rows[row];
      const r = b.rows[row];
      // TOLERANCES: centre of the row's disc within 5 px; its spread within 15%; the accepted dots to the left
      // of the rejected by the same amount, within 6 px.
      const centre = Math.hypot(o.x - r.x, o.y - r.y);
      const split = (reading) => reading.rejectedX - reading.acceptedX;
      expect(centre <= 5 && Math.abs(o.spread / r.spread - 1) <= 0.15 && Math.abs(split(o) - split(r)) <= 6,
        `combined, ${row}: one disc of ${r.dots} dots, centred ${centre.toFixed(1)} px from the original's, spread ${o.spread.toFixed(1)} / ${r.spread.toFixed(1)} px (original / recreation), accepted to the left of rejected by ${split(o).toFixed(1)} / ${split(r).toFixed(1)} px`);
    }
    const labelsOff = a.combinedRatios.map((label, i) => Math.hypot(label.x - b.combinedRatios[i].x, label.y - b.combinedRatios[i].y));
    expect(labelsOff.every((distance) => distance <= 10), `combined: each label is within 10 px of the original's (the furthest: ${Math.max(...labelsOff).toFixed(1)} px)`);
  }
  cellsAgree('separatedAgain', 'separated again');
  expect(original.departments.combineWordAtOnce === 'separate' && recreation.departments.combineWordAtOnce === 'separate' && original.departments.separateWordAtOnce === 'combine' && recreation.departments.separateWordAtOnce === 'combine', 'the button changes its word the moment it is pressed, in both');
  // TOLERANCE: the timetable is the same list of waits in both, but the original checks for a press only
  // every 100 ms and both wait on frames: within 350 ms over a sequence of 2.75 s (combine) or 2.75 s (separate).
  expect(Math.abs(original.departments.combineTook - recreation.departments.combineTook) <= 350, `a combine takes as long from the press to the combined labels: ${original.departments.combineTook} ms / ${recreation.departments.combineTook} ms (original / recreation)`);
  expect(Math.abs(original.departments.separateTook - recreation.departments.separateTook) <= 350, `a separation takes as long from the press to the twelve labels: ${original.departments.separateTook} ms / ${recreation.departments.separateTook} ms`);
  console.log('\n-- The move, in motion (every frame sampled; o original, r recreation)');
  {
    const at = (trace, time) => trace.reduce((best, sample) => (Math.abs(sample.at - time) < Math.abs(best.at - time) ? sample : best), trace[0]);
    const f = (n, width = 6) => n.toFixed(1).padStart(width);
    const phases = [
      ['opening', 'the page opens: the dots fly in from the two edges', [0, 33, 67, 100, 150, 200, 300, 500, 1000, 2000, 5000]],
      ['combine', 'combine pressed', [200, 400, 500, 600, 700, 800, 900, 1000, 1200, 1400, 1600, 1800, 2000, 2500, 3000, 5000, 7500]],
      ['separate', 'separate pressed', [200, 400, 500, 600, 700, 800, 900, 1000, 1200, 1400, 1600, 1800, 2000, 2500, 3000, 5000, 7500]],
    ];
    for (const [phase, title, times] of phases) {
      const o = original.motion[phase];
      const r = recreation.motion[phase];
      // The original looks for a press ten times a second, so a move may begin up to 100 ms later in one run
      // than in another. The recreation's trace is slid in time to where it best fits the original's, and
      // the slide is reported and limited.
      // A sample is compared with the recreation's at the same time, read between its two nearest frames.
      // How far apart they may be: 12 px, and at speed one frame's travel besides (a frame is 17 ms, and
      // in the opening the dots cover 75 px in one: half a frame out of step is then 37 px).
      const between = (trace, time) => { const next = trace.findIndex((sample) => sample.at >= time); if (next <= 0) return next === 0 ? trace[0] : trace[trace.length - 1]; const a = trace[next - 1]; const b = trace[next]; const w = (time - a.at) / (b.at - a.at); const mix = {}; for (const row of ['women', 'men']) { mix[row] = {}; for (const key of Object.keys(a[row])) mix[row][key] = a[row][key] + (b[row][key] - a[row][key]) * w; } return mix; };
      const keys = ['acceptedX', 'rejectedX', 'acceptedY', 'rejectedY'];
      const excess = (shift) => Math.max(...o.filter((sample) => sample.at < 4000).map((sample, i) => { const other = between(r, sample.at + shift); const travel = i > 0 ? Math.max(...['women', 'men'].flatMap((row) => keys.map((key) => Math.abs(sample[row][key] - o[i - 1][row][key])))) : 80; return Math.max(...['women', 'men'].flatMap((row) => keys.map((key) => Math.abs(sample[row][key] - other[row][key])))) - travel; }));
      const misfit = excess;
      let best = { shift: 0, misfit: Infinity };
      for (let shift = -150; shift <= 150; shift += 2) { const m = misfit(shift); if (m < best.misfit) best = { shift, misfit: m }; }
      const liveliest = (trace, row) => Math.max(...trace.map((sample) => sample[row].moved));
      const stillAt = (trace) => Math.round(Math.max(0, ...trace.filter((sample) => sample.men.moved > 0.01 || sample.women.moved > 0.01).map((sample) => sample.at)));
      const settled = (trace) => trace[trace.length - 1];
      console.log(`     ${title}`);
      console.log('       ms | men: accepted x  o / r | rejected x  o / r | spread  o / r | px moved a frame  o / r | women: accepted x  o / r | spread  o / r');
      for (const time of times) {
        const a = at(o, time);
        const b = between(r, time + best.shift);
        console.log(`    ${String(time).padStart(5)} | ${f(a.men.acceptedX, 15)} ${f(b.men.acceptedX)} | ${f(a.men.rejectedX, 9)} ${f(b.men.rejectedX)} | ${f(a.men.spread)} ${f(b.men.spread)} | ${a.men.moved.toFixed(2).padStart(13)} ${b.men.moved.toFixed(2).padStart(6)} | ${f(a.women.acceptedX, 17)} ${f(b.women.acceptedX)} | ${f(a.women.spread)} ${f(b.women.spread)}`);
      }
      // TOLERANCES. Random starts make two runs of the ORIGINAL differ by a few pixels in these means.
      // After the slide: the mean place of each row's accepted and rejected dots within 12 px of the
      // original's at every frame of the first four seconds (they travel some 475 px); the liveliest frame
      // within 20%; the spread at the end within 3%; still within 400 ms of each other.
      const lively = ['women', 'men'].map((row) => liveliest(r, row) / liveliest(o, row));
      const spreads = ['women', 'men'].map((row) => settled(r)[row].spread / settled(o)[row].spread);
      expect(Math.abs(best.shift) <= 120 && best.misfit <= 12 && lively.every((ratio) => Math.abs(ratio - 1) <= 0.2) && spreads.every((ratio) => Math.abs(ratio - 1) <= 0.03) && Math.abs(stillAt(o) - stillAt(r)) <= 400,
        `${title}: at every frame of the first four seconds, the mean place of each row's accepted dots and of its rejected dots is where the original has it, to within one frame's travel and ${Math.max(0, best.misfit).toFixed(1)} px more (the recreation's trace slid ${best.shift} ms to fit); the liveliest frame moves a dot ${liveliest(o, 'men').toFixed(1)} / ${liveliest(r, 'men').toFixed(1)} px (men, o / r); the last frame with any dot moving more than 0.01 px is at ${stillAt(o)} / ${stillAt(r)} ms; ${o.length} / ${r.length} frames sampled`);
    }
    note(`the move was photographed ${MOVE_FRAMES.join(', ')} ms after its labels began to fade (screenshots/40-move-combine-*, 41-move-separate-*). The fade began ${original.filmed.combine.fadeBegan} / ${recreation.filmed.combine.fadeBegan} ms after the press (combine) and ${original.filmed.separate.fadeBegan} / ${recreation.filmed.separate.fadeBegan} ms (separate), original / recreation; the frames were actually taken at ${original.filmed.combine.taken.join(', ')} (original, combine) and ${recreation.filmed.combine.taken.join(', ')} (recreation, combine)`);
  }

  console.log('\n-- The tooltips and what the mouse does');
  for (const name of Object.keys(original.tooltips).filter((name) => name !== 'afterLeaving')) {
    const a = original.tooltips[name];
    const b = recreation.tooltips[name];
    expect(same([a.words, a.colours, a.offset, a.dotRadius], [b.words, b.colours, b.offset, b.dotRadius]) && Math.abs(a.opacity - b.opacity) < 0.01 && Math.abs(a.width - b.width) <= 1 && Math.abs(a.height - b.height) <= 1,
      `${name}: "${a.words.join(' | ')}", ${a.offset[0]} px right of the mouse and ${-a.offset[1]} px above it, opacity ${a.opacity}, ${Math.round(a.width)} by ${Math.round(a.height)} px${a.dotRadius ? `, the dot grown to radius ${a.dotRadius}` : ''}`);
    differences({ ...a, left: 0, top: 0 }, { ...b, left: 0, top: 0 }).slice(0, 6).forEach(note);
  }
  expect(same(original.tooltips.afterLeaving, recreation.tooltips.afterLeaving), `with the mouse gone: tooltip opacity ${original.tooltips.afterLeaving.opacity}, the dot back to radius ${original.tooltips.afterLeaving.dotRadius}`);
  differences(original.tooltips.afterLeaving, recreation.tooltips.afterLeaving).forEach(note);
  const px = (pair) => [pair[0], String(parseFloat(pair[1]))];
  expect(same(px(original.sliceOutlineUnderMouse), px(recreation.sliceOutlineUnderMouse)), `a slice under the mouse is outlined ${original.sliceOutlineUnderMouse.join(' ')}`);
  expect(same(px(original.pointUnderMouse), px(recreation.pointUnderMouse)) && same(px(original.pointAfterMouse), px(recreation.pointAfterMouse)), `a point under the mouse is outlined ${original.pointUnderMouse.join(' ')}, and once left ${original.pointAfterMouse.join(' ')} (the original never puts the white back)`);

  // Not a pass or fail: how far each pair of screenshots is from the same picture, pixel by pixel, and a
  // third image per pair with the differing pixels in magenta over a faint copy of the original.
  console.log('\n-- The screenshots, pixel by pixel (for the eye: see REPORT.md for what each difference is)');
  {
    const page = await browser.newPage();
    await page.goto(`http://127.0.0.1:${PAGES[1].port}/lato.css`);
    const states = [...new Set(readdirSync(join(here, 'screenshots')).filter((name) => /-(original|recreation)\.png$/.test(name)).map((name) => name.replace(/-(original|recreation)\.png$/, '')))].sort();
    for (const state of states) {
      const [a, b] = ['original', 'recreation'].map((kind) => readFileSync(join(here, 'screenshots', `${state}-${kind}.png`)).toString('base64'));
      const compared = await page.evaluate(async (a, b) => {
        const load = async (data) => createImageBitmap(await (await fetch(`data:image/png;base64,${data}`)).blob());
        const [first, second] = [await load(a), await load(b)];
        const width = Math.min(first.width, second.width);
        const height = Math.min(first.height, second.height);
        const pixels = (bitmap) => { const canvas = new OffscreenCanvas(width, height); const context = canvas.getContext('2d'); context.drawImage(bitmap, 0, 0); return context.getImageData(0, 0, width, height); };
        const [one, two] = [pixels(first), pixels(second)];
        const canvas = document.createElement('canvas'); canvas.width = width; canvas.height = height;
        const context = canvas.getContext('2d');
        const out = context.createImageData(width, height);
        let differing = 0;
        let box = [width, height, 0, 0];
        for (let i = 0; i < one.data.length; i += 4) {
          // A pixel differs when any channel is more than 32 of 255 apart (anti-aliasing is less).
          const apart = Math.max(Math.abs(one.data[i] - two.data[i]), Math.abs(one.data[i + 1] - two.data[i + 1]), Math.abs(one.data[i + 2] - two.data[i + 2]));
          if (apart > 32) {
            differing++;
            const x = (i / 4) % width; const y = Math.floor(i / 4 / width);
            box = [Math.min(box[0], x), Math.min(box[1], y), Math.max(box[2], x), Math.max(box[3], y)];
            out.data.set([255, 0, 200, 255], i);
          } else {
            const grey = 255 - (255 - (one.data[i] + one.data[i + 1] + one.data[i + 2]) / 3) / 4;
            out.data.set([grey, grey, grey, 255], i);
          }
        }
        context.putImageData(out, 0, 0);
        return { differing, total: width * height, box, sameSize: first.width === second.width && first.height === second.height, sizes: [[first.width, first.height], [second.width, second.height]], png: canvas.toDataURL('image/png').split(',')[1] };
      }, a, b);
      writeFileSync(join(here, 'screenshots', `${state}-difference.png`), Buffer.from(compared.png, 'base64'));
      note(`${state}: ${compared.differing} of ${compared.total} pixels differ (${(100 * compared.differing / compared.total).toFixed(3)}%)${compared.differing ? `, all within x ${compared.box[0]}..${compared.box[2]}, y ${compared.box[1]}..${compared.box[3]} (device pixels)` : ''}${compared.sameSize ? '' : `; SIZES DIFFER ${JSON.stringify(compared.sizes)}`}`);
    }
    await page.close();
  }

  expect(same(original.pointsAfterMouse, recreation.pointsAfterMouse), `the scatter plot's eight outlines after two points have been visited: ${original.pointsAfterMouse.map((pair) => pair.join(' ')).join(', ')}`);

  console.log('\n-- The recreation itself');
  expect(recreation.problems.length === 0, `no console errors or warnings${recreation.problems.length ? `: ${[...new Set(recreation.problems)].join(' | ')}` : ''}`);
  note(`(the original reported: ${[...new Set(original.problems)].join(' | ') || 'nothing'})`);
  expect(recreation.globals.length === 0, `none of d3, angular, jQuery, $ or _ is defined in the page (the original defines ${original.globals.join(', ')})`);
  expect(same(recreation.scripts, ['bundle.js']) && same(recreation.sheets, ['lato.css', 'style.css']), `one script (${recreation.scripts.join(', ')}) and its own stylesheets (${recreation.sheets.join(', ')})`);
  // Library code, not the original's own words: the Makers paragraph says "d3.js" and "AngularJS" and links to them.
  const signatures = /d3\.(select|layout|scale|svg|geom|timer|range|format)|d3_[a-z]|angular\.module|\bng-(app|controller|include)\b|jquery|\$\.fn\b|\$\(|bootstrap|flat-?ui|underscore\.js|_\.(map|each|reduce)\(/i;
  for (const file of ['bundle.js', 'index.html', 'style.css']) {
    const text = readFileSync(join(here, 'public', file), 'utf8');
    const hit = text.match(signatures);
    expect(!hit, `public/${file} has nothing of D3, Angular, jQuery, Bootstrap, Flat UI or Underscore in it${hit ? `: "${text.slice(Math.max(0, hit.index - 40), hit.index + 60).replace(/\s+/g, ' ')}"` : ''}`);
  }
} finally {
  await browser.close();
  await Promise.all(servers.map((server) => new Promise((resolve) => server.close(resolve))));
}

console.log(failures.length ? `\n${failures.length} failed` : '\nall checks passed');
process.exit(failures.length ? 1 : 0);
