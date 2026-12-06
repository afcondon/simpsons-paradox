// Which CSS rules does the original actually use? Chrome's CSS coverage, after the page has
// loaded, the force view has combined, and the hoverable things have been hovered.
//   node tools/css-coverage.mjs <url> > used.css
import { pathToFileURL } from 'node:url';
const films = new URL('../../../hylograph-films/a-join-is-a-fold/node_modules', import.meta.url).pathname;
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
try {
  const page = await browser.newPage();
  await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 2 });
  await page.coverage.startCSSCoverage();
  await page.goto(process.argv[2], { waitUntil: 'networkidle2' });
  await new Promise((r) => setTimeout(r, 3000));
  for (const selector of ['.combine-button', 'a[href*=unc]', '.ui-slider.female .ui-slider-handle', '.arc path']) {
    await page.hover(selector);
    await new Promise((r) => setTimeout(r, 300));
  }
  await page.focus('.ui-slider.female .ui-slider-handle');
  const coverage = await page.coverage.stopCSSCoverage();
  for (const entry of coverage) {
    console.log(`/* ==== ${entry.url} ==== */`);
    for (const range of entry.ranges) console.log(entry.text.slice(range.start, range.end));
  }
} finally { await browser.close(); }
