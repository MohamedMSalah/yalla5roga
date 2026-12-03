import { createRequire } from 'node:module';
import { isDeepStrictEqual } from 'node:util';
import { lookup } from 'node:dns/promises';
import { readEnvironment } from '../scripts/environment.mjs';

export const backendRequire = createRequire(new URL('../backend/package.json', import.meta.url));
const { Client } = backendRequire('pg');
export const profile = readEnvironment('production');
export const source = { project: 'rough-mountain-69896781', branch: 'br-fragrant-heart-avfm4h2t', database: 'neondb', role: 'neondb_owner', schema: 'public' };
export const destination = { ...source, database: 'yalla5roga_database_v2' };
export const baseline = '20261202000000_database_v2_initial';
export const direct = URL.parse(profile.DIRECT_URL || profile.DATABASE_URL);
if (!direct) throw new Error('INVALID_SOURCE_CONFIGURATION');
direct.hostname = direct.hostname.replace(/-pooler(?=\.)/, '');
if (direct.protocol !== 'postgresql:' || !direct.hostname.endsWith('.neon.tech') ||
    direct.hostname !== profile.EXPECTED_DATABASE_HOST || direct.pathname !== '/' + source.database ||
    source.database !== profile.EXPECTED_DATABASE_NAME) throw new Error('SOURCE_CONFIG_MISMATCH');

export function targetUrl(expected) {
  const url = new URL(direct);
  url.pathname = '/' + expected.database;
  url.search = '?sslmode=verify-full';
  return url;
}
async function connectTarget(expected, writable, address) {
  if (writable && !isDeepStrictEqual(expected,destination)) throw new Error('DESTINATION_REQUIRED');
  const url = targetUrl(expected);
  const client = new Client({ host:address, port:Number(url.port || 5432), database:expected.database,
    user:decodeURIComponent(url.username), password:decodeURIComponent(url.password),
    ssl:{rejectUnauthorized:true,servername:url.hostname}, connectionTimeoutMillis:10000,
    options: '-c search_path=public -c lock_timeout=5000 -c idle_in_transaction_session_timeout=600000' +
      (writable ? '' : ' -c default_transaction_read_only=on') });
  try {
    await client.connect();
    const { rows: [actual] } = await client.query(`SELECT current_setting('neon.project_id',true) AS project,
      current_setting('neon.branch_id',true) AS branch,current_database() AS database,
      current_user AS role,current_schema() AS schema`);
    if (!isDeepStrictEqual(actual, expected)) throw new Error('TARGET_MISMATCH');
    return client;
  } catch (error) { await client.end().catch(() => {}); throw error; }
}

export async function openTarget(expected, writable = false) {
  const ips=await lookup(direct.hostname,{family:4,all:true});
  if (!ips.length) throw new Error('NEON_HOST_UNRESOLVED');
  for (let attempt=1; ; attempt++) {
    try { return await connectTarget(expected,writable,ips[(attempt-1)%ips.length].address); }
    catch (error) {
      const transient = ['ETIMEDOUT','ECONNRESET','EAI_AGAIN','57P03'].includes(error.code)
        || /timeout expired|connection terminated unexpectedly/i.test(error.message);
      if (!transient || attempt===3) throw error;
    }
  }
}
