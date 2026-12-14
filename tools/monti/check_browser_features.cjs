// Fails when a packaged browser is missing a feature the desktop app relies on.
//
//   node tools/monti/check_browser_features.cjs <folder with the built browser>
//
// The orange "Controlled by AI" border was once lost this way: the code lived
// only on the machine that built it, the next build came from git, and nothing
// noticed. A missing feature leaves no build error, so look for the text it
// compiles into the binaries. Windows stores it as UTF-16, macOS as ASCII.
const fs = require('fs');
const path = require('path');

const REQUIRED = [
  ['profile launch', ['monti-profile-launch']],
  ['fingerprint', ['monti-fingerprint-json']],
  ['authenticated proxy', ['monti-proxy-host']],
  // Either name: the desktop app writes both files.
  ['AI control border', ['monti-automation.json', 'scout-automation.json']],
];

const isBinary = (file) => {
  const head = Buffer.alloc(4);
  const fd = fs.openSync(file, 'r');
  fs.readSync(fd, head, 0, 4, 0);
  fs.closeSync(fd);
  return head.toString('latin1', 0, 2) === 'MZ' ||
    ['cffaedfe', 'cafebabe'].includes(head.toString('hex'));
};

function binaries(dir) {
  return fs.readdirSync(dir, {withFileTypes: true}).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isSymbolicLink()) return [];
    if (entry.isDirectory()) return binaries(full);
    return entry.isFile() && isBinary(full) ? [full] : [];
  });
}

const root = process.argv[2];
if (!root) {
  console.error('Usage: check_browser_features.cjs <browser folder>');
  process.exit(2);
}
const missing = new Map(REQUIRED);
for (const file of binaries(root)) {
  const data = fs.readFileSync(file);
  for (const [feature, names] of missing) {
    if (names.some((name) => data.includes(name) || data.includes(Buffer.from(name, 'utf16le')))) {
      missing.delete(feature);
    }
  }
  if (!missing.size) break;
}
if (missing.size) {
  console.error(`This browser is missing: ${[...missing.keys()].join(', ')}. Not packaging it.`);
  process.exit(1);
}
console.log(`Browser features present: ${REQUIRED.map(([feature]) => feature).join(', ')}.`);
