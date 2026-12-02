import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import rokuDeploy from 'roku-deploy';
import { getRokuConfig } from './roku-env.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

async function main() {
  const { host, username, password } = getRokuConfig(rootDir);
  if (!host) {
    throw new Error('ROKU_HOST is missing. Set it in .env or environment.');
  }
  if (!password) {
    throw new Error('Roku password is missing. Set ROKU_DEV_PASSWORD or ROKU_PASSWORD_FILE.');
  }

  console.log('Running BrighterScript lint + build...');
  const bslintBin = path.join(rootDir, 'node_modules', '@rokucommunity', 'bslint', 'dist', 'cli.js');
  const bscBin = path.join(rootDir, 'node_modules', 'brighterscript', 'dist', 'cli.js');
  execFileSync(process.execPath, [bslintBin], { cwd: rootDir, stdio: 'inherit' });
  execFileSync(process.execPath, [bscBin], { cwd: rootDir, stdio: 'inherit' });

  console.log(`Deploying Channel 62 1/2 package to Roku at ${host}...`);
  await rokuDeploy.publish({
    host,
    username,
    password,
    outDir: path.join(rootDir, 'out'),
    outFile: 'channel-sixty-two.zip',
    retainStagingDir: false
  });
  console.log('Deploy succeeded.');
}

main().catch((err) => {
  console.error(err?.message || err);
  process.exit(1);
});
