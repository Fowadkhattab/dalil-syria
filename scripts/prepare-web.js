const fs = require('fs');
const path = require('path');
const files = ['index.html','manifest.webmanifest','service-worker.js','icon-192.svg','icon-512.svg','hero-syria.jpg','robots.txt','sitemap.xml'];
const out = path.join(__dirname, '..', 'www');
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
for (const file of files) {
  const src = path.join(__dirname, '..', file);
  if (fs.existsSync(src)) fs.copyFileSync(src, path.join(out, file));
}
console.log('Prepared web app in www');
