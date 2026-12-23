// Checks the visualizer, packs it, and puts it on the Roku as the developer app.
// It's a separate app: the channel in src/ and its store package aren't touched.
//   node roku-visualizer/deploy.mjs [--pack-only | --screenshot <file without extension>]
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import rokuDeploy from 'roku-deploy';
import { getRokuConfig } from '../scripts/roku-env.mjs';

const here = path.dirname(fileURLToPath(import.meta.url)), root = path.resolve(here, '..');
const out = { outDir: path.join(here, 'out'), outFile: 'code-visualizer' };
const { host, username, password } = getRokuConfig(root);
const shot = process.argv.indexOf('--screenshot');
if (shot > 0) {
  const file = path.resolve(process.argv[shot + 1]);
  console.log(await rokuDeploy.takeScreenshot({ host, username, password, outDir: path.dirname(file), outFile: path.basename(file) }));
} else {
  if (!fs.existsSync(path.join(here, 'app/data/show.json'))) {
    console.error('The app doesn\'t know its film yet (app/data/show.json is missing). Run this first:\n  python roku-visualizer/render/parts.py --work <folder> --url <address of the film>');
    process.exit(1);
  }
  execFileSync(process.execPath, [path.join(root, 'node_modules/brighterscript/dist/cli.js'), '--project', path.join(here, 'bsconfig.json')], { stdio: 'inherit' });
  await rokuDeploy.createPackage({ ...out, rootDir: path.join(here, 'app'), stagingDir: path.join(here, 'out/staging'), files: ['manifest', 'source/**/*', 'components/**/*', 'images/**/*', 'data/**/*'] });
  if (!process.argv.includes('--pack-only')) { await rokuDeploy.publish({ ...out, host, username, password }); console.log('The visualizer is on the Roku.'); }
}
