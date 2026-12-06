const { chromium } = require('playwright');

const [base, server, outDir] = process.argv.slice(2);
if (!base || !server || !outDir) {
  console.error('usage: node tools/web_net_check.js <page_url> <ws_url> <out_dir>');
  process.exit(2);
}

async function openClient(browser, name) {
  const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
  const logs = [];
  page.on('console', (m) => logs.push(m.text()));
  const url = new URL(base);
  url.searchParams.set('server', server);
  await page.goto(url.toString());
  await page.waitForFunction(() => document.querySelector('canvas'), null, { timeout: 60000 });
  return { name, page, logs };
}

async function waitFor(client, pattern, timeout = 90000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    if (client.logs.some((l) => pattern.test(l))) return true;
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error(`${client.name}: no log matching ${pattern}\n${client.logs.join('\n')}`);
}

(async () => {
  const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
  const a = await openClient(browser, 'A');
  const b = await openClient(browser, 'B');
  await waitFor(a, /network: connected as peer/);
  await waitFor(b, /network: connected as peer/);
  await new Promise((r) => setTimeout(r, 3000));
  await a.page.screenshot({ path: `${outDir}/web_a_before.png` });
  await b.page.screenshot({ path: `${outDir}/web_b_before.png` });
  await a.page.click('canvas', { position: { x: 480, y: 270 } });
  await a.page.keyboard.down('KeyW');
  await new Promise((r) => setTimeout(r, 1500));
  await a.page.keyboard.up('KeyW');
  await new Promise((r) => setTimeout(r, 2000));
  await a.page.screenshot({ path: `${outDir}/web_a_after.png` });
  await b.page.screenshot({ path: `${outDir}/web_b_after.png` });
  for (const c of [a, b]) {
    const errors = c.logs.filter((l) => /ERROR/.test(l));
    console.log(`${c.name}: ${c.logs.filter((l) => /network:/.test(l)).join(' | ')} errors=${errors.length}`);
    errors.forEach((e) => console.log(`  ${e}`));
  }
  await browser.close();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
