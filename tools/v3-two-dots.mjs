// Ad hoc: in the original's page, with its own d3 3.2.7: dots tied to one fixed focus, the original's
// settings, ticked by hand at a held alpha. How far from the focus do they come to rest?
import { pathToFileURL } from 'node:url';
const films = new URL('../../../hylograph-films/a-join-is-a-fold/node_modules', import.meta.url).pathname;
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
try {
  const page = await browser.newPage();
  await page.goto('http://127.0.0.1:4201/');
  await new Promise((r) => setTimeout(r, 1500));
  for (const count of [2, 3, 6, 20]) {
    console.log(count, JSON.stringify(await page.evaluate((count) => {
      const focus = { x: 100, y: 100, charge: 0, fixed: true };
      const dots = d3.range(count).map((i) => ({ x: 100 + 30 * Math.cos(i * 2.4) * (1 + i / count), y: 100 + 30 * Math.sin(i * 2.4) * (1 + i / count), charge: -10000 / 82 }));
      const force = d3.layout.force().nodes([focus].concat(dots)).links(dots.map((dot) => ({ source: dot, target: focus })))
        .gravity(0).size([770, 400]).linkDistance(0).linkStrength(2).friction(0.2).charge((d) => d.charge);
      force.start();
      force.stop();
      const radii = () => dots.map((dot) => Math.hypot(dot.x - 100, dot.y - 100)).sort((a, b) => a - b).map((r) => Math.round(r * 1000) / 1000);
      const out = {};
      for (const alpha of [0.1, 0.02]) {
        for (let i = 0; i < 3000; i++) { force.alpha(alpha / 0.99); force.tick(); }
        force.stop();
        out[alpha] = radii();
      }
      return out;
    }, count)));
  }
} finally { await browser.close(); }
