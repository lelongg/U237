const { chromium } = require('playwright');

const [base, outDir] = process.argv.slice(2);
if (!base || !outDir) {
  console.error('usage: node tools/web_fullscreen_check.js <page_url> <out_dir>');
  process.exit(2);
}
const BUTTON = [715, 445];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const isFull = (page) => page.evaluate(() => !!document.fullscreenElement);

async function waitFull(page, wanted) {
  for (let i = 0; i < 20 && (await isFull(page)) !== wanted; i++) await sleep(500);
  return (await isFull(page)) === wanted;
}

(async () => {
  const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
  await page.goto(base);
  const manifest = await page.evaluate(() => fetch(document.querySelector('link[rel=manifest]').href).then((r) => r.json()));
  await page.waitForFunction(() => !document.getElementById('status'), null, { timeout: 180000 });
  await sleep(8000);
  await page.screenshot({ path: `${outDir}/0_home.png` });
  await page.mouse.click(...BUTTON);
  const entered = await waitFull(page, true);
  await sleep(1500);
  await page.screenshot({ path: `${outDir}/1_fullscreen.png` });
  await page.mouse.click(...BUTTON);
  const left = await waitFull(page, false);
  await sleep(1500);
  await page.screenshot({ path: `${outDir}/2_windowed.png` });
  await browser.close();
  const result = { manifest_display: manifest.display, entered, left };
  console.log(JSON.stringify(result));
  process.exit(entered && left && manifest.display === 'fullscreen' ? 0 : 1);
})();
