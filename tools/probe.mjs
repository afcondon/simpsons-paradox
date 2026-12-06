// Ad hoc probe: load a page in headless Chrome, report console output and failed requests,
// dump the DOM and take a full-page screenshot.
//   node tools/probe.mjs <url> <out-prefix> [wait-ms]
import { writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const films = new URL('../../../hylograph-films/a-join-is-a-fold/node_modules', import.meta.url).pathname;
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const [url, out, wait = '4000'] = process.argv.slice(2);
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 2 });
  page.on('console', (m) => console.log('console', m.type(), m.text()));
  page.on('pageerror', (e) => console.log('pageerror', String(e)));
  page.on('requestfailed', (r) => console.log('failed', r.url()));
  page.on('response', (r) => { if (r.status() >= 400) console.log('http', r.status(), r.url()); });
  await page.goto(url, { waitUntil: 'networkidle2' });
  await new Promise((r) => setTimeout(r, Number(wait)));
  writeFileSync(`${out}.html`, await page.evaluate(() => document.documentElement.outerHTML));
  await page.screenshot({ path: `${out}.png`, fullPage: true });
} finally { await browser.close(); }
