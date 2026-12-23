// SPIKE ONLY. Static server that logs each request, so we can see what AVPlayer really asks for.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
const [root, port] = [process.argv[2], Number(process.argv[3] || 8362)];
const T = { '.m3u8': 'application/vnd.apple.mpegurl', '.vtt': 'text/vtt' };
http.createServer((q, s) => {
  const f = path.join(root, decodeURIComponent(new URL(q.url, 'http://x').pathname));
  const ok = f.startsWith(root) && fs.existsSync(f) && fs.statSync(f).isFile();
  console.log(ok ? 200 : 404, q.url);
  if (!ok) { s.writeHead(404); s.end(); return; }
  s.writeHead(200, { 'Content-Type': T[path.extname(f)] || 'application/octet-stream' }); s.end(fs.readFileSync(f));
}).listen(port, '127.0.0.1');
