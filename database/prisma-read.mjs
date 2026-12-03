// Some Windows Prisma engines cannot reach every address advertised by Neon.
// Keep native status/diff checks on the same authenticated TLS endpoint as pg.
import net from 'node:net';
import tls from 'node:tls';
import { once } from 'node:events';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { backendRequire, baseline, destination, openTarget, targetUrl } from './target.mjs';

const { Client } = backendRequire('pg');
const expectedHash = process.argv[2];
const url = targetUrl(destination);
const serverName = url.hostname;
const sockets = new Set();
let server, verified, phase = 'identity';

function bridge(local, address) {
  const remote = net.connect({ host:address, port:Number(url.port || 5432) });
  for (const socket of [local,remote]) {
    sockets.add(socket);
    socket.on('error', () => { local.destroy(); remote.destroy(); });
    socket.on('close', () => sockets.delete(socket));
  }
  remote.once('connect', () => remote.write(Buffer.from('0000000804d2162f','hex')));
  remote.once('data', response => {
    if (response.length !== 1 || response[0] !== 83) { local.destroy(); remote.destroy(); return; }
    const channel = tls.connect({ socket:remote, servername:serverName, rejectUnauthorized:true });
    channel.on('error', () => local.destroy());
    channel.once('secureConnect', () => { local.pipe(channel); channel.pipe(local); });
    local.on('close', () => channel.destroy());
    channel.on('close', () => local.destroy());
  });
}
try {
  verified = await openTarget(destination);
  const address = verified.connection.stream.remoteAddress;
  server = net.createServer(local => bridge(local,address));
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  const local = new URL(url);
  local.hostname = '127.0.0.1';
  local.port = String(server.address().port);
  local.search = '?sslmode=disable&connect_timeout=25';
  const check = new Client({ connectionString:local.toString(), connectionTimeoutMillis:20000,
    options:'-c default_transaction_read_only=on' });
  try {
    await check.connect();
    const {rows:[r]}=await check.query(`SELECT current_database() db, current_user role,
      current_setting('neon.branch_id',true) branch,current_setting('neon.project_id',true) project,
      (SELECT checksum FROM public._prisma_migrations WHERE migration_name=$1 AND finished_at IS NOT NULL
      AND rolled_back_at IS NULL) hash`,[baseline]);
    if (r.db!==destination.database || r.role!==destination.role || r.branch!==destination.branch ||
        r.project!==destination.project || r.hash!==expectedHash) throw new Error('TARGET_MISMATCH');
  } finally { await check.end(); }
  const schema='prisma/schema.prisma';
  for(const args of [['migrate','status','--schema',schema],['migrate','diff','--from-schema-datasource',schema,
    '--to-schema-datamodel',schema,'--exit-code']]) {
    phase=args[1];
    const child=spawn(process.execPath,['node_modules/prisma/build/index.js',...args],{
      cwd:fileURLToPath(new URL('../backend/',import.meta.url)), windowsHide:true, stdio:['ignore','pipe','pipe'],
      env:{...process.env,DATABASE_URL:local.toString(),DIRECT_URL:local.toString()} });
    let log='';
    child.stdout.on('data',chunk=>log+=chunk); child.stderr.on('data',chunk=>log+=chunk);
    const [code]=await once(child,'close');
    const lines=log.split(/\r?\n/).filter(s=>/up to date|no difference detected|migrations? found|\bP[0-9]{4}\b/i.test(s));
    console.log(phase+' exit '+code,lines.join('\n'));
    if(code!==0) throw new Error('PRISMA_READ_FAILED');
  }
} catch (e) {
  const code = /^[A-Z0-9_]{2,48}$/.test(e.code || e.message) ? e.code || e.message : 'FAILED';
  console.error(phase+' ('+code+').'); process.exitCode=1;
} finally {
  for(const socket of sockets) socket.destroy();
  server?.close(); await verified?.end();
}
