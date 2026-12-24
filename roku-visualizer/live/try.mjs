// Puts only the live show on your Roku, without the rest of the channel. It uses the Roku in .env, like npm run deploy.
//
//   node roku-visualizer/live/try.mjs                               the show: watch it or play it
//   node roku-visualizer/live/try.mjs --mode play                   the game, without asking first (or: watch)
//   node roku-visualizer/live/try.mjs --opening                     the opening of the channel
//   node roku-visualizer/live/try.mjs --film http://<address>/film-1-   with film pictures from another server
//   node roku-visualizer/live/try.mjs --send http://<address>/shots [--from 20 --until 30]
//        drawn slowly, 60 pictures for each second of the song. A small copy of each picture (160 x 90, RGBA) is posted there.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import rokuDeploy from 'roku-deploy';
import { getRokuConfig } from '../../scripts/roku-env.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const { values } = parseArgs({ options: { film: { type: 'string' }, send: { type: 'string' }, from: { type: 'string' }, until: { type: 'string' }, mode: { type: 'string' }, opening: { type: 'boolean' } } });

const work = path.join(root, 'out/live-check');
fs.rmSync(work, { recursive: true, force: true });
for (const part of ['source', 'images', 'data/live', 'media', 'locale', 'manifest']) fs.cpSync(path.join(root, 'src', part), path.join(work, 'src', part), { recursive: true });
fs.rmSync(path.join(work, 'src/source/feedParser.bs'), { force: true });
fs.copyFileSync(path.join(here, 'LiveCheck.brs'), path.join(work, 'src/source/LiveCheck.brs'));

const options = [];
if (values.send && !values.mode) values.mode = 'watch'; // nobody is there to choose
if (values.mode) options.push(`mode: ${JSON.stringify(values.mode)}`);
if (values.film) options.push(`film: ${JSON.stringify(values.film)}`);
if (values.send) options.push('capture: 1.0 / 60', 'quiet: true', 'showPicture: CheckPicture', `send: ${JSON.stringify(values.send)}`);
for (const k of ['from', 'until']) if (values[k]) options.push(`${k}: ${Number(values[k]).toFixed(2)}`);
fs.writeFileSync(path.join(work, 'src/source/main.bs'), `sub Main()
    result = ${values.opening ? 'LiveOpening' : 'LiveShow'}({ ${options.join(', ')} })
    print "LIVE result "; FormatJson(result)
end sub
`);
const config = path.join(work, 'bsconfig.json');
fs.writeFileSync(config, JSON.stringify({ rootDir: path.join(work, 'src'), files: ['manifest', 'source/**/*', 'images/**/*', 'data/**/*', 'media/*.m4a', 'locale/**/*'], outFile: path.join(work, 'live.zip'), stagingDir: path.join(work, 'stage') }));
execFileSync(process.execPath, [path.join(root, 'node_modules/brighterscript/dist/cli.js'), '--project', config, '--log-level', 'error'], { stdio: 'inherit' });

const { host, username, password } = getRokuConfig(root);
await rokuDeploy.publish({ outDir: work, outFile: 'live.zip', host, username, password });
console.log('The live show is on your Roku. To put the channel back: npm run deploy');
