// Does the recreation draw and move in Safari? Drives the real Safari through safaridriver (which must be
// running: `safaridriver -p 4210`, and Safari must allow remote automation), loads the recreation and the
// original from `make serve`, and reads the same things out of both.
//   node tools/safari.mjs [out-dir]
import { writeFileSync, mkdirSync } from 'node:fs';
const out = process.argv[2] || 'screenshots/safari';
mkdirSync(out, { recursive: true });
const driver = 'http://127.0.0.1:4210';
const call = async (method, path, body) => {
  const response = await fetch(`${driver}${path}`, { method, headers: { 'content-type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
  const json = await response.json();
  if (json.value && json.value.error) throw new Error(`${path}: ${json.value.error}: ${json.value.message}`);
  return json.value;
};
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const session = await call('POST', '/session', { capabilities: { alwaysMatch: { browserName: 'safari' } } });
const at = `/session/${session.sessionId}`;
const run = (script, args = []) => call('POST', `${at}/execute/sync`, { script, args });
const shot = async (name) => writeFileSync(`${out}/${name}.png`, Buffer.from(await call('GET', `${at}/screenshot`), 'base64'));
const read = `
  const dots = [...document.querySelectorAll('svg.force-directed .node:not(.foci)')];
  const mean = (values) => values.reduce((s, v) => s + v, 0) / values.length;
  return {
    drawings: document.querySelectorAll('svg').length,
    dots: dots.length,
    meanX: Math.round(mean(dots.map((d) => Number(d.getAttribute('cx'))))),
    labels: [...document.querySelectorAll('text.year-ratio, text.combined-ratio')].map((t) => t.textContent).join(' '),
    button: document.querySelector('.combine-button').textContent.trim(),
    cells: [...document.querySelectorAll('table.table tbody td')].map((td) => [...td.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim()).filter((t) => /\\d/.test(t)).join(' '),
    verdict: document.querySelector('#declaration').textContent.trim(),
    donuts: [...document.querySelectorAll('[donut] text')].map((t) => t.textContent).join(' '),
    font: getComputedStyle(document.querySelector('.row p')).fontFamily + ' / loaded Lato: ' + document.fonts.check('13px Lato'),
    heights: [document.documentElement.scrollHeight, Math.round(document.querySelector('table.table').getBoundingClientRect().height), Math.round(document.querySelector('.force-directed-container').getBoundingClientRect().height)],
    errors: window.__errors || 'not recorded',
  };`;
try {
  await call('POST', `${at}/window/rect`, { width: 1280, height: 1000, x: 40, y: 40 });
  const results = {};
  for (const [kind, port] of [['original', 4201], ['recreation', 4203]]) {
    await call('POST', `${at}/url`, { url: `http://127.0.0.1:${port}/` });
    await run('window.__errors = []; window.addEventListener("error", (e) => window.__errors.push(String(e.message)));');
    await pause(7000);
    const loaded = await run(read);
    await shot(`${kind}-on-load`);
    await run('document.querySelector(".force-directed-container").scrollIntoView({ block: "center" })');
    await shot(`${kind}-departments`);
    await run('document.querySelector(".combine-button").click()');
    await pause(900);
    await shot(`${kind}-combining`);
    await pause(7000);
    const combined = await run(read);
    await shot(`${kind}-combined`);
    // The sliders by keyboard: the handle takes End and Home as it does in Chrome.
    await run(`const handle = document.querySelector('.ui-slider.male .ui-slider-handle'); handle.focus(); for (const type of ['keydown', 'keyup']) handle.dispatchEvent(new KeyboardEvent(type, { key: 'End', keyCode: 35, which: 35, bubbles: true }));`);
    await run(`const handle = document.querySelector('.ui-slider.female .ui-slider-handle'); handle.focus(); for (const type of ['keydown', 'keyup']) handle.dispatchEvent(new KeyboardEvent(type, { key: 'Home', keyCode: 36, which: 36, bubbles: true }));`);
    await pause(500);
    const slid = await run(read);
    await run('document.querySelector("table.table").scrollIntoView({ block: "center" })');
    await shot(`${kind}-paradox`);
    results[kind] = { loaded, combined, slid };
  }
  for (const state of ['loaded', 'combined', 'slid']) {
    const a = results.original[state];
    const b = results.recreation[state];
    for (const key of Object.keys(a)) {
      const same = JSON.stringify(a[key]) === JSON.stringify(b[key]);
      console.log(`${same ? 'same' : 'DIFF'} ${state}.${key}: ${JSON.stringify(a[key])}${same ? '' : ` | recreation ${JSON.stringify(b[key])}`}`);
    }
  }
} finally {
  await call('DELETE', at);
}
