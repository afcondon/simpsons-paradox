// Ad hoc: the dots of one cell of the departments view, after it has settled, in both pages.
//   node tools/dots.mjs <row> <column> [wait-ms]
import { pathToFileURL } from 'node:url';
const films = '/Users/afc/work/afc-work/hylograph-films/a-join-is-a-fold/node_modules';
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const [row, column, wait = '7000'] = process.argv.slice(2);
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
try {
  for (const port of [4201, 4203]) {
    const page = await browser.newPage();
    await page.setViewport({ width: 1280, height: 900 });
    await page.goto(`http://127.0.0.1:${port}/`);
    await new Promise((r) => setTimeout(r, Number(wait)));
    console.log(port, JSON.stringify(await page.evaluate((row, column) => [...document.querySelectorAll(`svg.force-directed .node.row-${row}.col-${column}`)].map((dot) => [dot.getAttribute('class').replace(/node |row-\w+ |col-\w /g, ''), Math.round(dot.getAttribute('cx') * 100) / 100, Math.round(dot.getAttribute('cy') * 100) / 100]), row, column)));
    await page.close();
  }
} finally { await browser.close(); }
