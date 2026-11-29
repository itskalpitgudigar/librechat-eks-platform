// Renders the PNG icons LibreChat ships (client/public/assets) from our SVGs.
// Run from the repo root after editing an SVG, then commit the PNGs:
//   npm i --no-save playwright && npx playwright install chromium
//   node branding/render-icons.cjs
const { chromium } = require('playwright');
const { readFileSync } = require('node:fs');

const dir = `${__dirname}/`;
const hex = readFileSync(`${dir}logo.svg`, 'utf8');
const square = readFileSync(`${dir}logo-square.svg`, 'utf8');

// [file name LibreChat expects, size in px, which SVG]
const icons = [
  ['favicon-16x16.png', 16, hex],
  ['favicon-32x32.png', 32, hex],
  ['icon-192x192.png', 192, hex],
  ['apple-touch-icon-180x180.png', 180, square], // iOS fills transparency with black, so full-bleed
  ['maskable-icon.png', 512, square], // Android crops it to a circle/squircle
];

(async () => {
const browser = await chromium.launch();
for (const [name, size, svg] of icons) {
  const page = await browser.newPage({ viewport: { width: size, height: size }, deviceScaleFactor: 1 });
  const sized = svg.replace('<svg ', `<svg width="${size}" height="${size}" `);
  await page.setContent(`<html><body style="margin:0;background:transparent">${sized}</body></html>`);
  await page.locator('svg').screenshot({ path: `${dir}assets/${name}`, omitBackground: true });
  await page.close();
  console.log(`wrote branding/assets/${name}`);
}
await browser.close();
})();
