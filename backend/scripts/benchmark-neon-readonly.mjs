import { lookup } from "node:dns/promises";
import { once } from "node:events";
import { performance } from "node:perf_hooks";
import { connect as connectTcp } from "node:net";
import { connect as connectTls } from "node:tls";
import { PrismaClient } from "@prisma/client";
import pg from "pg";

const raw = process.env.DATABASE_URL;
if (!raw) throw new Error("DATABASE_URL is required");
const source = new URL(raw);
const expectedHost = process.env.EXPECTED_DATABASE_HOST?.replaceAll('"', "");
const expectedDatabase = process.env.EXPECTED_DATABASE_NAME?.replaceAll('"', "");
const targetHost = source.hostname.replace("-pooler.", ".");
if (!expectedHost || targetHost !== expectedHost || !expectedDatabase || source.pathname !== `/${expectedDatabase}`) {
  throw new Error("Refusing an unverified database target");
}
const samples = Number(process.env.DB_BENCHMARK_SAMPLES ?? 12);
if (!Number.isInteger(samples) || samples < 5 || samples > 30) throw new Error("DB_BENCHMARK_SAMPLES must be 5–30");
const coldSamples = Math.min(samples, 5);

const round = value => Math.round(value * 100) / 100;
const stats = values => {
  const sorted = [...values].sort((a, b) => a - b);
  const percentile = p => sorted[Math.ceil((p / 100) * sorted.length) - 1];
  return { n: sorted.length, p50: round(percentile(50)), p95: round(percentile(95)),
    p99: round(percentile(99)), max: round(sorted.at(-1)) };
};
const measure = async work => {
  const start = performance.now();
  await work();
  return performance.now() - start;
};
const urlFor = pooled => {
  const url = new URL(raw);
  url.hostname = pooled ? source.hostname : targetHost;
  url.searchParams.delete("channel_binding");
  url.searchParams.delete("pgbouncer");
  url.searchParams.set("connect_timeout", "10");
  url.searchParams.set("connection_limit", "1");
  url.searchParams.set("pool_timeout", "10");
  if (pooled) url.searchParams.set("pgbouncer", "true");
  return url;
};
const tlsHandshake = async (hostname, address) => {
  const socket = connectTcp({ host: address, port: 5432, timeout: 10000 });
  socket.once("timeout", () => socket.destroy(new Error("TLS connection timeout")));
  try {
    await once(socket, "connect");
    const request = Buffer.alloc(8);
    request.writeInt32BE(8, 0);
    request.writeInt32BE(80877103, 4); // PostgreSQL SSLRequest
    socket.write(request);
    const [response] = await once(socket, "data");
    if (response[0] !== 0x53) throw new Error("PostgreSQL refused TLS");
    const secure = connectTls({ socket, servername: hostname, rejectUnauthorized: true });
    await once(secure, "secureConnect");
  } finally { socket.destroy(); }
};

const result = { sampleCount: samples, coldConnectSamples: coldSamples, target: "verified Neon host",
  dns: {}, tcp: {}, tls: {}, pg: {}, prisma: {} };
for (const pooled of [false, true]) {
  const label = pooled ? "pooled" : "direct";
  const url = urlFor(pooled);
  const dns = [], tcp = [], tls = [], pgConnect = [], pgQuery = [], pgAcquire = [], prismaConnect = [], prismaQuery = [];
  try {
    for (let i = 0; i < samples; i++) dns.push(await measure(() => lookup(url.hostname)));
    const address = await lookup(url.hostname);
    for (let i = 0; i < samples; i++) {
      tcp.push(await measure(() => new Promise((resolve, reject) => {
        const socket = connectTcp({ host: address.address, port: 5432, timeout: 10000 });
        socket.once("connect", () => { socket.destroy(); resolve(); });
        socket.once("error", reject);
        socket.once("timeout", () => { socket.destroy(); reject(new Error("TCP timeout")); });
      })));
      tls.push(await measure(() => tlsHandshake(url.hostname, address.address)));
    }
    const pgUrl = new URL(url);
    for (const key of ["connection_limit", "pool_timeout", "pgbouncer"]) pgUrl.searchParams.delete(key);
    for (let i = 0; i < coldSamples; i++) {
      const client = new pg.Client({ connectionString: pgUrl.toString(), connectionTimeoutMillis: 10000 });
      try {
        pgConnect.push(await measure(() => client.connect()));
        if (i === 0) for (let j = 0; j < samples; j++) pgQuery.push(await measure(() => client.query("SELECT 1")));
      } finally { await client.end().catch(() => {}); }
    }
    const pool = new pg.Pool({ connectionString: pgUrl.toString(), max: 5, connectionTimeoutMillis: 10000 });
    try {
      const initial = await pool.connect();
      initial.release();
      for (let i = 0; i < samples; i++) {
        const start = performance.now();
        const client = await pool.connect();
        pgAcquire.push(performance.now() - start);
        client.release();
      }
    } finally { await pool.end(); }
    for (let i = 0; i < coldSamples; i++) {
      const prisma = new PrismaClient({ datasources: { db: { url: url.toString() } } });
      try {
        prismaConnect.push(await measure(() => prisma.$connect()));
        if (i === 0) for (let j = 0; j < samples; j++) prismaQuery.push(await measure(() => prisma.$queryRaw`SELECT 1`));
      } finally { await prisma.$disconnect().catch(() => {}); }
    }
  } catch (error) {
    result[label + "Error"] = error?.code ?? error?.name ?? "unknown";
    process.exitCode = 1;
  }
  result.dns[label] = dns.length ? stats(dns) : null;
  result.tcp[label] = tcp.length ? stats(tcp) : null;
  result.tls[label] = tls.length ? stats(tls) : null;
  result.pg[label] = { connect: pgConnect.length ? stats(pgConnect) : null,
    select1: pgQuery.length ? stats(pgQuery) : null, acquire: pgAcquire.length ? stats(pgAcquire) : null };
  result.prisma[label] = { connect: prismaConnect.length ? stats(prismaConnect) : null,
    select1: prismaQuery.length ? stats(prismaQuery) : null };
}
console.log(JSON.stringify(result, null, 2));
