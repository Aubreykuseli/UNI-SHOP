// Reads scripts/secrets.env, checks it, adds FIREBASE_SERVICE_ACCOUNT from the JSON key file
// as a single line, and writes scripts/.secrets.final.env for "supabase secrets set".
const fs = require('fs');
const path = require('path');

const src = path.join(__dirname, 'secrets.env');
if (!fs.existsSync(src)) {
  console.error('Missing scripts\\secrets.env. Run scripts\\gen-secrets.cmd first.');
  process.exit(1);
}

const vals = {};
for (const line of fs.readFileSync(src, 'utf8').split(/\r?\n/)) {
  const t = line.trim();
  if (!t || t.startsWith('#')) continue;
  const i = t.indexOf('=');
  if (i < 1) continue;
  vals[t.slice(0, i).trim()] = t.slice(i + 1).trim().replace(/^(['"])(.*)\1$/, '$2');
}

const saPath = path.join(__dirname, 'firebase-service-account.json');
if (fs.existsSync(saPath)) {
  try {
    vals.FIREBASE_SERVICE_ACCOUNT = JSON.stringify(JSON.parse(fs.readFileSync(saPath, 'utf8')));
  } catch (e) {
    console.error('scripts\\firebase-service-account.json is not valid JSON: ' + e.message);
    process.exit(1);
  }
}

const required = [
  'NOTIFY_WEBHOOK_SECRET', 'REVIEW_SECRET', 'PAYCHANGU_SECRET_KEY',
  'PAYCHANGU_WEBHOOK_SECRET', 'GEOAPIFY_API_KEY',
  'FIREBASE_SERVICE_ACCOUNT',
];
const missing = required.filter((k) => !vals[k]);
if (missing.length) {
  console.error('These secrets are still empty:\n  ' + missing.join('\n  '));
  if (missing.includes('FIREBASE_SERVICE_ACCOUNT')) {
    console.error('\nFor FIREBASE_SERVICE_ACCOUNT, save the key as scripts\\firebase-service-account.json');
  }
  process.exit(1);
}
// Google shows app passwords in groups of four. Spaces must go.
if (vals.GMAIL_APP_PASSWORD) vals.GMAIL_APP_PASSWORD = vals.GMAIL_APP_PASSWORD.replace(/\s+/g, '');

const out = Object.entries(vals)
  .filter(([, v]) => v !== '')
  .map(([k, v]) => (k === 'FIREBASE_SERVICE_ACCOUNT' ? `${k}='${v}'` : `${k}=${v}`));
fs.writeFileSync(path.join(__dirname, '.secrets.final.env'), out.join('\n') + '\n');
console.log('Checked ' + out.length + ' secrets.');
