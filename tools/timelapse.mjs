// Ad hoc: press the combine button and photograph the departments view at set times after, in both
// pages; also sample where the first department's foci are, every frame.
//   node tools/timelapse.mjs <out-dir> [press-twice]
import { pathToFileURL } from 'node:url';
import { writeFileSync } from 'node:fs';
const films = '/Users/afc/work/afc-work/hylograph-films/a-join-is-a-fold/node_modules';
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const out = process.argv[2];
const second = process.argv[3] === 'twice';
const times = [600, 900, 1300, 1800, 2600, 6000];
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
try {
  for (const [kind, port] of [['original', 4201], ['recreation', 4203]]) {
    const page = await browser.newPage();
    await page.setViewport({ width: 1280, height: 900 });
    await page.goto(`http://127.0.0.1:${port}/`);
    await new Promise((r) => setTimeout(r, 7000));
    await page.$eval('.force-directed-container', (element) => element.scrollIntoView({ block: 'center' }));
    if (second) { await page.click('.combine-button'); await new Promise((r) => setTimeout(r, 9000)); }
    await page.evaluate(() => {
      window.__trace = [];
      const started = performance.now();
      const sample = () => {
        const at = (selector) => { const e = document.querySelector(selector); return [Math.round(e.getAttribute('cx') * 10) / 10]; };
        const dots = [...document.querySelectorAll('svg.force-directed .node.row-men.num')].map((d) => Number(d.getAttribute('cx')));
        const reds = [...document.querySelectorAll('svg.force-directed .node.row-men.denom')].map((d) => Number(d.getAttribute('cx')));
        const mean = (a) => Math.round(a.reduce((s, v) => s + v, 0) / a.length * 10) / 10;
        window.__trace.push([Math.round(performance.now() - started), ...at('.node.row-men.col-a.foci-0'), ...at('.node.row-men.col-a.foci-1'), ...at('.node.row-men.col-f.foci-0'), mean(dots), mean(reds)]);
        if (performance.now() - started < 7000) requestAnimationFrame(sample);
      };
      requestAnimationFrame(sample);
    });
    const started = Date.now();
    await page.click('.combine-button');
    const box = await page.$eval('.force-directed-container', (e) => { const b = e.getBoundingClientRect(); return { x: b.left, y: b.top, width: b.width, height: b.height }; });
    for (const time of times) {
      await new Promise((r) => setTimeout(r, Math.max(0, time - (Date.now() - started))));
      await page.screenshot({ path: `${out}/${time}-${kind}.png`, clip: box, captureBeyondViewport: false });
    }
    await new Promise((r) => setTimeout(r, 1500));
    const trace = await page.evaluate(() => window.__trace);
    writeFileSync(`${out}/trace-${kind}.json`, JSON.stringify(trace));
    console.log(kind, 'ms, focusA0, focusA1, focusF0, mean accepted x, mean rejected x');
    for (const row of trace.filter((_, i) => i % 6 === 0).slice(0, 60)) console.log(row.join('\t'));
    await page.close();
  }
} finally { await browser.close(); }
