import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import rokuDeploy from 'roku-deploy';
import { getRokuConfig } from './roku-env.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

function checkDeviceHasKey({ host, username, password }) {
  const cfg = [
    'digest',
    `user = "${username}:${password}"`,
    `url = "http://${host}/plugin_package"`
  ].join('\n') + '\n';
  const html = execFileSync('curl.exe', ['-sS', '-K', '-'], { input: cfg, encoding: 'utf8' });
  const match = html.match(/"dev_id":"([^"]*)","dev_key":(true|false)/);
  if (!match) {
    return { devId: '', hasKey: false };
  }
  return { devId: match[1], hasKey: match[2] === 'true' };
}

function runGenKey(host) {
  return new Promise((resolve, reject) => {
    const sock = net.createConnection({ host, port: 8080 });
    let buffer = '';
    let sent = false;
    let settled = false;

    const finish = (err, res) => {
      if (settled) return;
      settled = true;
      try {
        sock.end('exit\r\n');
        sock.destroy();
      } catch {
        // ignore close errors
      }
      if (err) reject(err);
      else resolve(res);
    };

    const timer = setTimeout(() => {
      finish(new Error('Timed out waiting for Roku genkey response on port 8080.'));
    }, 45000);

    sock.on('error', (err) => {
      clearTimeout(timer);
      finish(err);
    });

    sock.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      if (!sent && buffer.includes('>')) {
        sent = true;
        buffer = '';
        sock.write('genkey\r\n');
        return;
      }
      if (!sent) return;
      const pwMatch = buffer.match(/Password\s*:\s*([^\r\n]+)/i);
      const devMatch = buffer.match(/Dev\s*ID\s*:\s*([0-9a-f]+)/i);
      if (pwMatch && devMatch && (buffer.trimEnd().endsWith('>') || /Success|completed/i.test(buffer))) {
        clearTimeout(timer);
        finish(null, {
          signingPassword: pwMatch[1].trim(),
          devId: devMatch[1].trim()
        });
      }
    });
  });
}

async function main() {
  const { host, username, password } = getRokuConfig(rootDir);
  if (!host) {
    throw new Error('ROKU_HOST is missing. Set it in .env or environment.');
  }
  if (!password) {
    throw new Error('Roku password is missing. Set ROKU_DEV_PASSWORD or ROKU_PASSWORD_FILE.');
  }

  const sshDir = path.join(os.homedir(), '.ssh');
  const signingPwFile = process.env.ROKU_SIGNING_PASSWORD_FILE || path.join(sshDir, 'roku-signing-password.txt');
  const devIdFile = path.join(sshDir, 'roku-dev-id.txt');
  const rekeyBackupFile = path.join(sshDir, 'channel62-rekey-backup.pkg');

  const keyState = checkDeviceHasKey({ host, username, password });
  const forceGenKey = process.argv.includes('--genkey');
  let signingPassword = '';
  let devId = keyState.devId;

  if (!keyState.hasKey || forceGenKey) {
    console.log(`Generating Roku signing key on ${host} via telnet 8080 (genkey)...`);
    const generated = await runGenKey(host);
    signingPassword = generated.signingPassword;
    devId = generated.devId;
    fs.mkdirSync(sshDir, { recursive: true, mode: 0o700 });
    fs.writeFileSync(signingPwFile, `${signingPassword}\n`, { encoding: 'utf8', mode: 0o600 });
    fs.writeFileSync(devIdFile, `${devId}\n`, { encoding: 'utf8', mode: 0o600 });
    console.log(`Generated Roku DevID ${devId} and saved signing password securely to ${signingPwFile}.`);
  } else {
    if (!fs.existsSync(signingPwFile)) {
      throw new Error(`Device already has a signing key (DevID: ${devId}), but signing password file is missing: ${signingPwFile}. Re-run with --genkey if this key has never been published to Roku Store.`);
    }
    signingPassword = fs.readFileSync(signingPwFile, 'utf8').trim();
    if (!signingPassword) {
      throw new Error(`Signing password file is empty: ${signingPwFile}`);
    }
    console.log(`Using existing Roku signing key (DevID: ${devId}) from ${signingPwFile}.`);
  }

  console.log('Running BrighterScript lint + build...');
  const bslintBin = path.join(rootDir, 'node_modules', '@rokucommunity', 'bslint', 'dist', 'cli.js');
  const bscBin = path.join(rootDir, 'node_modules', 'brighterscript', 'dist', 'cli.js');
  execFileSync(process.execPath, [bslintBin], { cwd: rootDir, stdio: 'inherit' });
  execFileSync(process.execPath, [bscBin], { cwd: rootDir, stdio: 'inherit' });

  const outDir = path.join(rootDir, 'out');
  console.log(`Sideloading Channel 62 1/2 build to Roku at ${host}...`);
  await rokuDeploy.publish({
    host,
    username,
    password,
    outDir,
    outFile: 'channel-sixty-two.zip',
    retainStagingDir: false
  });

  console.log('Signing and downloading Store .pkg file from Roku...');
  const signOpts = {
    host,
    username,
    password,
    signingPassword,
    stagingDir: path.join(rootDir, 'src'),
    outDir,
    outFile: 'channel-sixty-two'
  };
  const remotePkgPath = await rokuDeploy.signExistingPackage(signOpts);
  const localPkgPath = await rokuDeploy.retrieveSignedPackage(remotePkgPath, signOpts);
  const pkgStats = fs.statSync(localPkgPath);

  if (!fs.existsSync(rekeyBackupFile)) {
    fs.copyFileSync(localPkgPath, rekeyBackupFile);
    console.log(`Saved permanent rekey backup package to ${rekeyBackupFile}`);
  }

  console.log(`Signed package ready: ${localPkgPath} (${(pkgStats.size / 1024).toFixed(1)} KB, DevID: ${devId})`);
}

main().catch((err) => {
  console.error(err?.message || err);
  process.exit(1);
});
