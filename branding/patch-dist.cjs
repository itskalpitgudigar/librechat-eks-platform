// Patches LibreChat's built web app (/app/client/dist) for the InfraHive brand.
// Runs once, during "docker build" (see Dockerfile). Usage:
//   node patch-dist.cjs /app/client/dist
//
// Three jobs:
//
// 1. index.html: the page title and description browsers show before the app
//    has loaded (LibreChat swaps in APP_TITLE once it has), and a link to our
//    stylesheet, assets/infrahive.css.
// 2. manifest.webmanifest: the name and colour used when someone installs the
//    site as an app ("Add to home screen").
// 3. Caches. LibreChat's build left two kinds of copies of the files we change:
//    - Pre-compressed .gz/.br twins of big files, which the server prefers
//      over the plain file. They still hold the OLD content, so we delete
//      them; the server then sends the plain (patched) file.
//    - sw.js, the "service worker" that keeps an offline copy of the icons in
//      each visitor's browser. It lists every file with a fingerprint (an MD5
//      hash of its content) and only downloads a file again when the
//      fingerprint changes. We recompute the fingerprints of the files we
//      replaced, so returning visitors get the new logo too.
//
// If LibreChat changes its build and something here no longer matches, the
// script prints a WARNING and carries on: the image still works, only that
// bit of branding is missed. CI shows the warnings in the build log.

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const APP_NAME = 'InfraHive';
const DESCRIPTION = 'InfraHive: AI chat, built on LibreChat';
const THEME_COLOR = '#0F766E'; // dark teal from the logo

const dist = process.argv[2];
if (!dist || !fs.existsSync(path.join(dist, 'index.html'))) {
  console.error(`usage: node patch-dist.cjs <client dist folder>; no index.html in "${dist}"`);
  process.exit(1);
}

const warn = (msg) => console.log(`WARNING: ${msg}`);
const rel = (file) => path.relative(dist, file).split(path.sep).join('/');
const changed = new Set(); // files (relative to dist) whose content we replaced

// Our icons were copied over LibreChat's by the Dockerfile.
for (const name of fs.readdirSync(path.join(dist, 'assets'))) {
  if (/^(favicon-.*|icon-.*|apple-touch-icon.*|maskable-icon)\.png$|^logo\.svg$/.test(name)) {
    changed.add(`assets/${name}`);
  }
}

// ---------- 1. index.html ----------
{
  const file = path.join(dist, 'index.html');
  let html = fs.readFileSync(file, 'utf8');
  const before = html;
  html = html.replace(/<title>[^<]*<\/title>/, `<title>${APP_NAME}</title>`);
  html = html.replace(
    /(<meta\s+name="description"\s+content=")[^"]*(")/,
    `$1${DESCRIPTION}$2`,
  );
  if (html === before) warn('index.html: title/description not found, left as is');

  // Our stylesheet (assets/infrahive.css). The ?v=<fingerprint> changes when
  // the file does, so browsers never keep a stale copy (assets are cached for
  // 2 days, index.html is never cached).
  const css = path.join(dist, 'assets', 'infrahive.css');
  if (fs.existsSync(css)) {
    const v = crypto.createHash('md5').update(fs.readFileSync(css)).digest('hex').slice(0, 10);
    const link = `<link rel="stylesheet" href="assets/infrahive.css?v=${v}" />`;
    if (html.includes('</head>')) {
      html = html.replace('</head>', `    ${link}\n  </head>`);
    } else {
      warn('index.html: no </head>, stylesheet not linked');
    }
  }
  fs.writeFileSync(file, html);
  changed.add('index.html');
}

// ---------- 2. manifest.webmanifest ----------
{
  const file = path.join(dist, 'manifest.webmanifest');
  if (fs.existsSync(file)) {
    const manifest = JSON.parse(fs.readFileSync(file, 'utf8'));
    manifest.name = APP_NAME;
    manifest.short_name = APP_NAME;
    manifest.description = DESCRIPTION;
    manifest.theme_color = THEME_COLOR;
    fs.writeFileSync(file, JSON.stringify(manifest));
    changed.add('manifest.webmanifest');
  } else {
    warn('manifest.webmanifest not found, install name stays "LibreChat"');
  }
}

// ---------- 3a. service worker fingerprints ----------
{
  const file = path.join(dist, 'sw.js');
  if (fs.existsSync(file)) {
    let sw = fs.readFileSync(file, 'utf8');
    let updated = 0;
    for (const url of changed) {
      const md5 = crypto
        .createHash('md5')
        .update(fs.readFileSync(path.join(dist, url)))
        .digest('hex');
      const u = url.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      // Workbox writes entries as {url:"…",revision:"…"} (either order,
      // keys quoted or not).
      const patterns = [
        new RegExp(`("?url"?\\s*:\\s*"${u}"\\s*,\\s*"?revision"?\\s*:\\s*")[0-9a-f]+(")`, 'g'),
        new RegExp(`("?revision"?\\s*:\\s*")[0-9a-f]+("\\s*,\\s*"?url"?\\s*:\\s*"${u}")`, 'g'),
      ];
      for (const re of patterns) {
        sw = sw.replace(re, (_m, a, b) => {
          updated += 1;
          return `${a}${md5}${b}`;
        });
      }
    }
    if (updated === 0) warn('sw.js: no fingerprints matched; returning visitors may see old icons');
    fs.writeFileSync(file, sw);
    changed.add('sw.js');
    console.log(`sw.js: updated ${updated} fingerprint(s)`);
  } else {
    warn('sw.js not found');
  }
}

// ---------- 3b. stale pre-compressed twins ----------
for (const url of changed) {
  for (const ext of ['.gz', '.br']) {
    const twin = path.join(dist, url + ext);
    if (fs.existsSync(twin)) {
      fs.unlinkSync(twin);
      console.log(`removed stale ${rel(twin)}`);
    }
  }
}

console.log(`patched: ${[...changed].sort().join(', ')}`);
