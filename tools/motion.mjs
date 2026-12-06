// The move, measured: sample the departments view every frame through the opening fly-in, a combine and
// a separation, in both pages, and print the two side by side at fixed times.
//   node tools/motion.mjs [original-port recreation-port]
// Per sample, for the men's row: where its accepted and rejected dots are on average (x), how far its
// dots are spread about their own mean (root mean square, px), how far a dot moved since the frame
// before on average (px: the jostle), and the furthest any dot is from the mean of its cell.
import { pathToFileURL } from 'node:url';
const films = new URL('../../../hylograph-films/a-join-is-a-fold/node_modules', import.meta.url).pathname;
const { default: puppeteer } = await import(pathToFileURL(`${films}/puppeteer-core/lib/esm/puppeteer/puppeteer-core.js`));
const ports = { original: Number(process.argv[2] || 4201), recreation: Number(process.argv[3] || 4203) };
const sampler = () => {
  window.__samples = [];
  window.__since = null;
  let before = null;
  const sample = () => {
    // Time runs from the first frame in which the dots exist.
    if (!document.querySelector('svg.force-directed .node.row-men:not(.foci)')) { requestAnimationFrame(sample); return; }
    if (window.__since === null) window.__since = performance.now();
    const dots = [...document.querySelectorAll('svg.force-directed .node.row-men:not(.foci)')].map((d) => ({ x: Number(d.getAttribute('cx')), y: Number(d.getAttribute('cy')), accepted: d.classList.contains('num') }));
    const mean = (values) => values.reduce((s, v) => s + v, 0) / values.length;
    const accepted = dots.filter((d) => d.accepted);
    const rejected = dots.filter((d) => !d.accepted);
    const cx = mean(dots.map((d) => d.x));
    const cy = mean(dots.map((d) => d.y));
    const moved = before ? mean(dots.map((d, i) => Math.hypot(d.x - before[i].x, d.y - before[i].y))) : 0;
    before = dots;
    window.__samples.push({ at: performance.now() - window.__since, acceptedX: mean(accepted.map((d) => d.x)), rejectedX: mean(rejected.map((d) => d.x)), spread: Math.sqrt(mean(dots.map((d) => (d.x - cx) ** 2 + (d.y - cy) ** 2))), ySpread: Math.sqrt(mean(dots.map((d) => (d.y - cy) ** 2))), moved });
    requestAnimationFrame(sample);
  };
  requestAnimationFrame(sample);
};
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true });
const traces = {};
try {
  for (const [kind, port] of Object.entries(ports)) {
    const page = await browser.newPage();
    await page.setViewport({ width: 1280, height: 900 });
    await page.evaluateOnNewDocument(sampler);
    await page.goto(`http://127.0.0.1:${port}/`);
    await page.waitForSelector('svg.force-directed circle.node');
    const take = async (after) => { await new Promise((r) => setTimeout(r, after)); const samples = await page.evaluate(() => { const s = window.__samples; window.__samples = []; return s; }); return samples; };
    traces[kind] = { opening: await take(6500) };
    await page.$eval('.force-directed-container', (element) => element.scrollIntoView({ block: 'center' }));
    for (const phase of ['combine', 'separate']) {
      await page.evaluate(() => { window.__samples = []; window.__since = performance.now(); });
      await page.click('.combine-button');
      traces[kind][phase] = await take(8000);
    }
    await page.close();
  }
} finally { await browser.close(); }
const at = (trace, time) => trace.reduce((best, s) => (Math.abs(s.at - time) < Math.abs(best.at - time) ? s : best), trace[0]);
const f = (n) => n.toFixed(1).padStart(6);
for (const phase of ['opening', 'combine', 'separate']) {
  console.log(`\n${phase}: ms | accepted x  o / r | rejected x  o / r | spread  o / r | jostle px/frame  o / r    (o original, r recreation)`);
  const times = phase === 'opening' ? [0, 17, 33, 50, 67, 83, 100, 133, 167, 200, 250, 300, 400, 500, 700, 1000, 1500, 2000, 3000, 5000, 6000] : [200, 400, 500, 600, 700, 800, 900, 1000, 1200, 1400, 1600, 1800, 2000, 2200, 2500, 3000, 4000, 5000, 7000];
  for (const time of times) {
    const o = at(traces.original[phase], time);
    const r = at(traces.recreation[phase], time);
    console.log(`${String(time).padStart(5)} | ${f(o.acceptedX)} ${f(r.acceptedX)} | ${f(o.rejectedX)} ${f(r.rejectedX)} | ${f(o.spread)} ${f(r.spread)} | ${o.moved.toFixed(2).padStart(6)} ${r.moved.toFixed(2).padStart(6)}`);
  }
  const frames = (trace) => `${trace.length} frames, last motion above 0.01 px/frame at ${Math.round(Math.max(0, ...trace.filter((s) => s.moved > 0.01).map((s) => s.at)))} ms`;
  console.log(`  original: ${frames(traces.original[phase])}; recreation: ${frames(traces.recreation[phase])}`);
}
