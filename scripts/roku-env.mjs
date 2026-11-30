import fs from 'node:fs';
import path from 'node:path';

/**
 * Load key=value pairs from the repo .env file without overriding existing process env vars.
 */
export function loadLocalEnv(rootDir) {
  const envPath = path.join(rootDir, '.env');
  if (!fs.existsSync(envPath)) {
    return;
  }
  const lines = fs.readFileSync(envPath, 'utf8').split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) {
      continue;
    }
    const eqIndex = line.indexOf('=');
    if (eqIndex <= 0) {
      continue;
    }
    const key = line.slice(0, eqIndex).trim();
    let value = line.slice(eqIndex + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (!process.env[key]) {
      process.env[key] = value;
    }
  }
}

/**
 * Resolve Roku connection config from environment and .env without logging secrets.
 */
export function getRokuConfig(rootDir) {
  loadLocalEnv(rootDir);
  const host = (process.env.ROKU_HOST || '').trim();
  const username = (process.env.ROKU_USERNAME || 'rokudev').trim();
  let password = (process.env.ROKU_DEV_PASSWORD || '').trim();
  const passwordFile = (process.env.ROKU_PASSWORD_FILE || '').trim();

  if (!password && passwordFile) {
    if (!fs.existsSync(passwordFile)) {
      throw new Error(`ROKU_PASSWORD_FILE not found: ${passwordFile}`);
    }
    password = fs.readFileSync(passwordFile, 'utf8').trim();
  }

  return { host, username, password };
}
