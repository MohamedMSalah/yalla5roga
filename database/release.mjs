// Run from the owning checkout, after preservation and local rehearsal.
import { spawnSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync, unlinkSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { rootCertificates } from 'node:tls';
import { fileURLToPath } from 'node:url';
import { setDefaultAutoSelectFamily } from 'node:net';
import { setDefaultResultOrder } from 'node:dns';
import { baseline, destination, openTarget, targetUrl } from './target.mjs';

setDefaultAutoSelectFamily(false);
setDefaultResultOrder('ipv4first');
const [action, expectedHash, postgresBin, catalogPath] = process.argv.slice(2);
const root = fileURLToPath(new URL('../', import.meta.url));
const backend = join(root, 'backend');
const migrations = join(backend, 'prisma', 'migrations');
const certFile = join(tmpdir(), 'yalla-v2-public-roots-' + randomBytes(12).toString('hex') + '.pem');
const psql = postgresBin ? join(postgresBin, 'psql.exe') : 'psql';
let client;
let stage = 'preflight';
function requireTrue(ok, code) { if (!ok) throw new Error(code); }
function command(executable, args, env, printPlans = false) {
  const result = spawnSync(executable, args, { cwd:backend, windowsHide:true, env, encoding:'utf8', maxBuffer:16 * 1024 * 1024 });
  if (result.error || result.status !== 0) {
    const text = (result.stderr || '') + (result.stdout || '');
    const diagnostic = text.match(/\bP\d{4}\b/)?.[0] || text.match(/ERROR:\s+([0-9A-Z]{5}):/)?.[1] || result.error?.code || 'FAILED';
    console.error(stage + ': ' + diagnostic + '; exit ' + result.status);
    if (stage === 'migration_status' || stage === 'drift') {
      const summary = text.split(/\r?\n/).filter(line=>line.trim() && !/postgres(?:ql)?:\/\/|password|credential|Datasource\s|DATABASE_URL/i.test(line));
      console.error(summary.join('\n').slice(0,4500));
    }
    throw new Error('COMMAND_FAILED');
  }
  if (printPlans) console.log(result.stdout);
}
try {
  requireTrue(['Deploy','Import','Verify','PrismaStatus'].includes(action), 'UNKNOWN_ACTION');
  const dirs = readdirSync(migrations,{withFileTypes:true}).filter(f=>f.isDirectory()).map(f=>f.name);
  requireTrue(dirs.length === 1 && dirs[0] === baseline, 'EXPECTED_SINGLE_BASELINE');
  const hash = createHash('sha256').update(readFileSync(join(migrations,baseline,'migration.sql'))).digest('hex');
  requireTrue(hash === expectedHash?.toLowerCase(), 'REHEARSAL_CHECKSUM_MISMATCH');
  client = await openTarget(destination);
  const { rows:[acl] } = await client.query(`SELECT NOT EXISTS (SELECT FROM pg_database,
    LATERAL aclexplode(coalesce(datacl,acldefault('d',datdba))) a
    WHERE datname=current_database() AND a.grantee=0 AND a.privilege_type='CONNECT') AS private`);
  requireTrue(acl.private, 'DESTINATION_CONNECT_PRIVILEGES_CHANGED');
  const url = targetUrl(destination);
  writeFileSync(certFile,rootCertificates.join('\n'),{flag:'wx'});
  const sqlEnv = { ...process.env, PGHOST:url.hostname, PGPORT:url.port || '5432', PGDATABASE:destination.database,
    PGUSER:decodeURIComponent(url.username), PGPASSWORD:decodeURIComponent(url.password),
    PGSSLROOTCERT:certFile, PGSSLMODE:'verify-full', PGCLIENTENCODING:'UTF8' };
  const sql = (file, print = false) => command(psql,['-X','--no-password','-v','ON_ERROR_STOP=1','-v','VERBOSITY=verbose',
    ...Object.entries(destination).flatMap(([k,v])=>['-v','expected_' + k + '=' + v]),'-f',file],sqlEnv,print);
  url.searchParams.set('sslmode','require');
  url.searchParams.set('sslaccept','strict');
  url.searchParams.set('sslcert',certFile);
  url.searchParams.set('connect_timeout','20');
  const prismaEnv = { ...process.env, DATABASE_URL:url.toString(), DIRECT_URL:url.toString(), PRISMA_HIDE_UPDATE_MESSAGE:'true' };
  const prisma = args => command(process.execPath,['node_modules/prisma/build/index.js',...args],prismaEnv);
  const historyMatches = async () => {
    const history=(await client.query('SELECT migration_name,checksum,finished_at,rolled_back_at FROM public._prisma_migrations')).rows;
    requireTrue(history.length===1 && history[0].migration_name===baseline && history[0].checksum===hash &&
      history[0].finished_at && !history[0].rolled_back_at,'REMOTE_HISTORY_DIFFERS');
  };
  if (action === 'Deploy') {
    stage='empty_destination';
    const {rows:[m]}=await client.query("SELECT to_regclass('public._prisma_migrations') IS NOT NULL AS installed");
    if (!m.installed) {
      sql(join(root,'database/01_reset_database.sql'));
      sql(join(root,'database/02_create_database.sql'));
      stage='prisma_deploy';
      prisma(['migrate','deploy','--schema','prisma/schema.prisma']);
    }
    await historyMatches();
    stage='reference_seed';
    sql(join(root,'database/03_seed_reference_data.sql'));
  } else {
    await historyMatches();
    if (action==='Import') {
      stage='catalog_import'; requireTrue(!!catalogPath,'CATALOG_FILE_REQUIRED');
      sql(resolve(catalogPath));
    }
  }
  if (action==='Verify') {
    stage='integrity_and_plans';
    sql(join(root,'database/04_validate_database.sql'),true);
  }
  if (action==='Verify' || action==='PrismaStatus') {
    stage='prisma_status_and_drift';
    command(process.execPath,[join(root,'database/prisma-read.mjs'),hash],process.env,true);
  }
  const counts=(await client.query(`SELECT (SELECT count(*)::int FROM countries) countries,(SELECT count(*)::int FROM users) accounts,
    (SELECT count(*)::int FROM governorates) governorates,(SELECT count(*)::int FROM areas) areas,(SELECT count(*)::int FROM places) places,
    (SELECT count(*)::int FROM place_sources) place_sources,(SELECT count(*)::int FROM place_import_candidates) staged,
    postgis_lib_version() postgis`)).rows[0];
  console.log(JSON.stringify({action,target:destination,baseline,sha256:hash,...counts}));
} catch (error) {
  const diagnostic = /^[A-Z0-9_]{2,48}$/.test(error.code || error.message) ? error.code || error.message : 'FAILED';
  console.error(stage + ' stopped (' + diagnostic + ').');process.exitCode=1;
} finally { await client?.end(); try { unlinkSync(certFile); } catch (e) { if (e.code!=='ENOENT') throw e; } }
