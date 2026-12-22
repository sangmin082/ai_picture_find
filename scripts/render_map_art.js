#!/usr/bin/env node
// Turn the SVGs written by draw_map_art.py into @2x/@3x PNG image sets.
//   node scripts/render_map_art.js build/map-art [SpotTheAI/Resources/Assets.xcassets/Map]
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

(async () => {
  const src = process.argv[2] || 'build/map-art';
  const out = process.argv[3] || path.join(__dirname, '..', 'SpotTheAI', 'Resources', 'Assets.xcassets', 'Map');
  const index = JSON.parse(fs.readFileSync(path.join(src, 'index.json'), 'utf8'));
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  const browser = await chromium.launch();
  for (const scale of [2, 3]) {
    const page = await browser.newPage({ deviceScaleFactor: scale });
    for (const { name, width, height } of index) {
      const svg = fs.readFileSync(path.join(src, `${name}.svg`), 'utf8');
      await page.setViewportSize({ width: Math.ceil(width), height: Math.ceil(height) });
      await page.setContent(`<body style="margin:0;background:transparent">${svg}</body>`);
      const dir = path.join(out, `${name}.imageset`);
      fs.mkdirSync(dir, { recursive: true });
      await page.screenshot({ path: path.join(dir, `${name}@${scale}x.png`), omitBackground: true });
      fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({
        images: [
          { idiom: 'universal', scale: '1x' },
          { idiom: 'universal', scale: '2x', filename: `${name}@2x.png` },
          { idiom: 'universal', scale: '3x', filename: `${name}@3x.png` },
        ],
        info: { author: 'xcode', version: 1 },
      }, null, 2) + '\n');
    }
    await page.close();
  }
  await browser.close();
  console.log(`${index.length} image sets -> ${out}`);
})();
