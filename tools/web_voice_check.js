const { chromium } = require('playwright');

const [base, server, outDir] = process.argv.slice(2);
if (!base || !server || !outDir) {
  console.error('usage: node tools/web_voice_check.js <page_url> <ws_url> <out_dir>');
  process.exit(2);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function openClient(context, name) {
  const page = await context.newPage();
  const logs = [];
  page.on('console', (m) => logs.push(m.text()));
  const url = new URL(base);
  url.searchParams.set('server', server);
  await page.goto(url.toString());
  return { name, page, logs };
}

async function voiceStats(client) {
  return client.page.evaluate(() => (window.u237Voice ? JSON.parse(window.u237Voice.stats()) : null));
}

async function waitVoice(client, test, label, timeout = 120000) {
  const start = Date.now();
  let last = null;
  while (Date.now() - start < timeout) {
    last = await voiceStats(client);
    if (last && test(last)) return last;
    await sleep(500);
  }
  throw new Error(`${client.name}: ${label} not reached, last stats ${JSON.stringify(last)}\n${client.logs.join('\n')}`);
}

const onlyPeer = (s) => Object.values(s.peers)[0];

(async () => {
  const browser = await chromium.launch({
    args: [
      '--enable-unsafe-swiftshader',
      '--use-angle=swiftshader',
      '--use-fake-ui-for-media-stream',
      '--use-fake-device-for-media-stream',
      '--autoplay-policy=no-user-gesture-required',
    ],
  });
  const context = await browser.newContext({ viewport: { width: 960, height: 540 }, permissions: ['microphone'] });
  const a = await openClient(context, 'A');
  const b = await openClient(context, 'B');
  const heard = (s) => s.mic === 'on' && Object.keys(s.peers).length === 1 && onlyPeer(s).state === 'connected' && onlyPeer(s).energy > 0;
  const statsA = await waitVoice(a, heard, 'voice connected');
  const statsB = await waitVoice(b, heard, 'voice connected');
  console.log('A near:', JSON.stringify(statsA));
  console.log('B near:', JSON.stringify(statsB));
  if (statsB.loopback !== 'on') throw new Error(`echo-cancelling loopback not running: ${statsB.loopback}`);
  const near = await waitVoice(b, (s) => onlyPeer(s).volume > 0.9, 'full volume when close', 30000);
  await a.page.screenshot({ path: `${outDir}/voice_a_near.png` });
  await b.page.screenshot({ path: `${outDir}/voice_b_near.png` });
  const energyGain = async (ms) => {
    const before = onlyPeer(await voiceStats(b)).energy;
    await sleep(ms);
    await voiceStats(b);
    await sleep(500);
    return onlyPeer(await voiceStats(b)).energy - before;
  };
  const talking = await energyGain(5000);
  await a.page.mouse.click(587, 421);
  await sleep(1500);
  await a.page.mouse.click(256, 36);
  await waitVoice(a, (s) => !s.transmitting, 'A muted', 60000);
  await sleep(2000);
  const silent = await energyGain(5000);
  console.log(`B hears A: energy +${talking.toFixed(3)} talking, +${silent.toFixed(3)} muted`);
  await a.page.screenshot({ path: `${outDir}/voice_a_muted.png` });
  if (!(silent < talking / 4)) throw new Error('muting A did not silence it for B');
  for (const c of [a, b]) {
    const errors = c.logs.filter((l) => /ERROR|voice:/.test(l));
    console.log(`${c.name}: errors=${errors.length}`);
    errors.forEach((e) => console.log(`  ${e}`));
  }
  console.log(`RESULT ok near_volume=${onlyPeer(near).volume}`);
  await browser.close();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
