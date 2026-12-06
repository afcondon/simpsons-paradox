// Ad hoc: at window widths other than the 1280 of the check, are the blocks of the two pages still in
// the same places? (The pages from `make serve`.)   node tools/narrow.mjs 1000 800 600
import { pathToFileURL } from 'node:url';
const films = new URL('../../../hylograph-films/a-join-is-a-fold/node_modules', import.meta.url).pathname;
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
const read = () => [...document.querySelectorAll('.title h1, .title p, .container h4, .row p, .row li, .row blockquote, .row svg, .row td, .combine-button, .ui-slider')].map((element) => { const b = element.getBoundingClientRect(); return [element.tagName.toLowerCase() + ' ' + (element.textContent || '').trim().slice(0, 20), b.left + scrollX, b.top + scrollY, b.width, b.height]; });
try {
  for (const width of process.argv.slice(2).map(Number)) {
    const boxes = [];
    for (const port of [4201, 4203]) {
      const page = await browser.newPage();
      await page.setViewport({ width, height: 900 });
      await page.setRequestInterception(true);
      page.on('request', (request) => (/twitter/.test(request.url()) ? request.abort() : request.continue()));
      await page.goto(`http://127.0.0.1:${port}/`, { waitUntil: 'load' });
      await page.evaluate(() => document.fonts.ready);
      await new Promise((r) => setTimeout(r, 3000));
      boxes.push(await page.evaluate(read));
      await page.close();
    }
    const off = boxes[0].map((box, i) => ({ what: box[0], by: Math.max(...[1, 2, 3, 4].map((k) => Math.abs(box[k] - (boxes[1][i] || [])[k]))) })).filter((entry) => !(entry.by <= 1));
    console.log(`${width} px wide: ${boxes[0].length} / ${boxes[1].length} blocks; ${off.length} more than a pixel apart${off.length ? ': ' + off.slice(0, 8).map((entry) => `${entry.what} (${entry.by.toFixed(0)} px)`).join('; ') : ''}`);
  }
} finally { await browser.close(); }
