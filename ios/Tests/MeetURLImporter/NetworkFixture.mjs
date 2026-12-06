import { spawn } from 'node:child_process';
import { createServer } from 'node:http';

const lef = '<LENEX><MEETS><MEET name="Loopback"><SESSIONS><SESSION date="2026-01-01"/></SESSIONS></MEET></MEETS></LENEX>';
const server = createServer((request, response) => {
  switch (request.url) {
    case '/meet':
      response.writeHead(302, { Location: '/final/page.html' }).end();
      break;
    case '/final/page.html':
      response.writeHead(200, { 'Content-Type': 'text/html' }).end('<a href="stale-results.lxf">Old results</a><a href="broken-results.lxf">Broken results</a><a href="entries.lef">Entries</a>');
      break;
    case '/final/ergebnis.lef':
    case '/final/entries.lef?X-Amz-Signature=secret':
      response.writeHead(200, { 'Content-Type': 'application/xml' }).end(lef);
      break;
    case '/too-large.lef':
      response.writeHead(200, { 'Content-Length': 25_000_001 }).end(Buffer.alloc(25_000_001));
      break;
    case '/too-large-stream.lef':
      response.writeHead(200).write(Buffer.alloc(25_000_001));
      response.end();
      break;
    case '/invalid.lef':
      response.writeHead(200, { 'Content-Type': 'application/xml' }).end('<not-a-meet/>');
      break;
    case '/final/broken-results.lxf':
      response.writeHead(200).end('<not-a-meet/>');
      break;
    case '/final/entries.lef':
      response.writeHead(302, { Location: '/final/entries.lef?X-Amz-Signature=secret' }).end();
      break;
    case '/private-redirect.lef':
      response.writeHead(302, { Location: 'https://169.254.169.254/file.lef' }).end();
      break;
    case '/off-device.lef':
      response.writeHead(302, { Location: 'http://example.invalid/meet.lef' }).end();
      break;
    default:
      response.writeHead(404).end();
  }
});
server.listen(0, '127.0.0.1', () => {
  const probe = spawn(process.argv[2], [`http://127.0.0.1:${server.address().port}`], { stdio: 'inherit' });
  probe.on('close', (code) => {
    server.close();
    process.exitCode = code ?? 1;
  });
});
