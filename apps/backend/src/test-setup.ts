import * as fs from 'node:fs';
import * as path from 'node:path';

const envTestPath = path.resolve(__dirname, '../.env.test');
if (fs.existsSync(envTestPath)) {
  const lines = fs.readFileSync(envTestPath, 'utf8').split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    const key = trimmed.slice(0, eq).trim();
    const val = trimmed.slice(eq + 1).trim().replace(/^["']|["']$/g, '');
    if (key === 'DATABASE_URL_TEST' && !process.env.DATABASE_URL_TEST) {
      process.env.DATABASE_URL_TEST = val;
    } else if (key !== 'DATABASE_URL' && !(key in process.env)) {
      process.env[key] = val;
    }
  }
}

const testUrl = process.env.DATABASE_URL_TEST?.trim();
if (!testUrl) {
  throw new Error(
    'FAIL-CLOSED: DATABASE_URL_TEST is required for Jest tests. Refusing to fall back to development DATABASE_URL.',
  );
}

let dbName = '';
try {
  dbName = new URL(testUrl).pathname.replace(/^\//, '');
} catch {
  throw new Error('FAIL-CLOSED: DATABASE_URL_TEST is not a valid URL.');
}

if (!dbName || dbName === 'grocery_erp' || !dbName.endsWith('_test')) {
  throw new Error(
    `FAIL-CLOSED: Refusing to run tests against non-test database "${dbName}". Expected a *_test database (e.g. grocery_erp_test).`,
  );
}

process.env.DATABASE_URL = testUrl;
