const { chromium } = require('playwright');

const [base, outDir] = process.argv.slice(2);
if (!base || !outDir) {
  console.error('usage: node tools/web_fullscreen_check.js <page_url> <out_dir>');
  process.exit(2);
}
const BUTTON = [715, 445];
const NEUTRAL = [480, 120];
const SOLO = [345, 446];
const START = [480, 455];
const tap = (page, [x, y]) => page.touchscreen.tap(x, y);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const isFull = (page) => page.evaluate(() => !!document.fullscreenElement);

async function waitFull(page, wanted) {
  for (let i = 0; i < 20 && (await isFull(page)) !== wanted; i++) await sleep(500);
  return (await isFull(page)) === wanted;
}

(async () => {
  const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 960, height: 540 }, hasTouch: true });
  await page.goto(base);
  const manifest = await page.evaluate(() => fetch(document.querySelector('link[rel=manifest]').href).then((r) => r.json()));
  await page.waitForFunction(() => !document.getElementById('status'), null, { timeout: 180000 });
  await sleep(8000);
  await page.screenshot({ path: `${outDir}/0_home.png` });
  await tap(page, BUTTON);
  const entered = await waitFull(page, true);
  await sleep(1500);
  await page.screenshot({ path: `${outDir}/1_fullscreen.png` });
  await page.evaluate(() => document.exitFullscreen());
  await waitFull(page, false);
  await tap(page, NEUTRAL);
  const restored = await waitFull(page, true);
  await sleep(1500);
  await tap(page, BUTTON);
  const left = await waitFull(page, false);
  await sleep(1500);
  await page.screenshot({ path: `${outDir}/2_windowed.png` });
  await tap(page, NEUTRAL);
  await sleep(2000);
  const stayed = !(await isFull(page));
  if (process.env.MATCH) {
    await tap(page, SOLO);
    await sleep(8000);
    await tap(page, START);
    await sleep(Number(process.env.WAIT_S || 60) * 1000);
    await page.screenshot({ path: `${outDir}/3_match_windowed.png` });
  }
  await browser.close();
  const result = { manifest_display: manifest.display, entered, restored, left, stayed };
  console.log(JSON.stringify(result));
  process.exit(entered && restored && left && stayed && manifest.display === 'fullscreen' ? 0 : 1);
})();
