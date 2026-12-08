const { chromium } = require('playwright');

const [base, outDir] = process.argv.slice(2);
if (!base || !outDir) {
  console.error('usage: node tools/web_texture_check.js <page_url> <out_dir>');
  process.exit(2);
}

const GPUS = {
  desktop: { hide: ['WEBGL_compressed_texture_etc', 'WEBGL_compressed_texture_etc1', 'WEBGL_compressed_texture_astc'], pack: 'index_desktop.pck' },
  mobile: { hide: ['WEBGL_compressed_texture_s3tc', 'WEBGL_compressed_texture_s3tc_srgb', 'EXT_texture_compression_bptc'], pack: 'index.pck' },
};
const TEXTURE_ERROR = /compressedTexImage|\.ctex|No loader found|Failed loading resource/;

function hideExtensions(hidden) {
  for (const proto of [WebGLRenderingContext.prototype, WebGL2RenderingContext.prototype]) {
    const getExtension = proto.getExtension;
    const getSupported = proto.getSupportedExtensions;
    proto.getExtension = function (name) {
      return hidden.includes(name) ? null : getExtension.call(this, name);
    };
    proto.getSupportedExtensions = function () {
      return (getSupported.call(this) || []).filter((e) => !hidden.includes(e));
    };
  }
}

async function run(browser, name, gpu, query) {
  const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
  await page.addInitScript(hideExtensions, gpu.hide);
  const logs = [];
  const packs = [];
  page.on('console', (m) => logs.push(m.text()));
  page.on('request', (r) => {
    const file = new URL(r.url()).pathname.split('/').pop();
    if (file.endsWith('.pck')) packs.push(file);
  });
  const url = new URL(base);
  for (const [k, v] of Object.entries(query)) url.searchParams.set(k, v);
  await page.goto(url.toString());
  await page.waitForFunction(() => !document.getElementById('status'), null, { timeout: 180000 });
  await new Promise((r) => setTimeout(r, 5000));
  await page.mouse.click(480, 455);
  await new Promise((r) => setTimeout(r, Number(process.env.WAIT_S || 40) * 1000));
  require('fs').writeFileSync(`${outDir}/${name}.log`, logs.join('\n'));
  await page.screenshot({ path: `${outDir}/${name}.png` });
  await page.close();
  const errors = logs.filter((l) => TEXTURE_ERROR.test(l));
  return { name, packs, errors };
}

(async () => {
  const browser = await chromium.launch({ args: ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'] });
  const results = [];
  for (const [name, gpu] of Object.entries(GPUS)) {
    const r = await run(browser, name, gpu, {});
    r.ok = r.packs.length === 1 && r.packs[0] === gpu.pack && r.errors.length === 0;
    results.push(r);
  }
  if (process.env.REPRO) {
    const r = await run(browser, 'desktop_forced_mobile_pack', GPUS.desktop, { textures: 'mobile' });
    r.ok = r.errors.length > 0;
    results.push(r);
  }
  await browser.close();
  for (const r of results) {
    console.log(`${r.ok ? 'OK  ' : 'FAIL'} ${r.name}: pack=${r.packs.join(',')} texture_errors=${r.errors.length}`);
    r.errors.slice(0, 5).forEach((e) => console.log(`  ${e}`));
  }
  process.exit(results.every((r) => r.ok) ? 0 : 1);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
