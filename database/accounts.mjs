// Use accounts.ps1. It owns the current-user DPAPI key and private directory ACL.
import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { isDeepStrictEqual } from 'node:util';
import { rootCertificates } from 'node:tls';
import { backendRequire as require, profile, source, destination, baseline, direct, openTarget } from './target.mjs';

const { Client } = require('pg');
const [action, dir, postgresBin] = process.argv.slice(2);
const key = Buffer.from(process.env.YALLA_V2_ARCHIVE_KEY ?? '', 'base64');
delete process.env.YALLA_V2_ARCHIVE_KEY;
const sourceColumns = ['created_at','default_transportation_mode','id','image_url','name','notification_preferences','password_hash','phone','updated_at'];
const utc = "SET LOCAL TIME ZONE 'UTC'";
let stage = 'configuration';

function ensure(ok, reason) {
  if (!ok) throw new Error(reason);
}
function encrypt(name, bytes) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', key, iv);
  cipher.setAAD(Buffer.from(name));
  const data = Buffer.concat([cipher.update(bytes), cipher.final()]);
  writeFileSync(join(dir, name), Buffer.concat([iv, cipher.getAuthTag(), data]), { flag: 'wx' });
}
function decrypt(name) {
  const file = readFileSync(join(dir, name));
  const cipher = createDecipheriv('aes-256-gcm', key, file.subarray(0, 12));
  cipher.setAAD(Buffer.from(name));
  cipher.setAuthTag(file.subarray(12, 28));
  return Buffer.concat([cipher.update(file.subarray(28)), cipher.final()]);
}
function sanitizedManifest(value) {
  return createHash('sha256').update(value).digest('hex');
}
async function readAccounts(client) {
  const { rows: columns } = await client.query(`SELECT column_name FROM information_schema.columns
      WHERE table_schema='public' AND table_name='users' ORDER BY column_name COLLATE "C"`);
  ensure(isDeepStrictEqual(columns.map(r => r.column_name), sourceColumns), 'REVIEW_ACCOUNT_COLUMNS');
  const { rows: [pending] } = await client.query(`SELECT
    EXISTS(SELECT 1 FROM account_deletions WHERE completed_at IS NULL) OR
    EXISTS(SELECT 1 FROM account_deletion_media) AS deletion`);
  ensure(!pending.deletion, 'PENDING_ACCOUNT_DELETION');
  // PostgreSQL serializes timestamps with their full fractional precision. JS Date loses microseconds.
  return (await client.query('SELECT to_jsonb(u) AS account FROM users u ORDER BY id COLLATE "C"')).rows.map(r => r.account);
}
async function firebaseState(rows) {
  ensure(!process.env.FIREBASE_AUTH_EMULATOR_HOST &&
    profile.FIREBASE_PROJECT_ID === profile.EXPECTED_FIREBASE_PROJECT_ID, 'FIREBASE_TARGET_MISMATCH');
  const { initializeApp, cert, deleteApp } = require('firebase-admin/app');
  const { getAuth } = require('firebase-admin/auth');
  const app = initializeApp({ projectId: profile.FIREBASE_PROJECT_ID, credential: cert({
    projectId: profile.FIREBASE_PROJECT_ID, clientEmail: profile.FIREBASE_CLIENT_EMAIL,
    privateKey: profile.FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n') }) }, 'database-v2-preservation');
  const status = {};
  try {
    for (let i = 0; i < rows.length; i += 100) {
      const batch = rows.slice(i, i + 100);
      const result = await getAuth(app).getUsers(batch.map(r => ({ uid: r.id })));
      ensure(result.notFound.length === 0 && result.users.length === batch.length, 'FIREBASE_UID_MISMATCH');
      for (const account of batch) {
        const user = result.users.find(u => u.uid === account.id);
        ensure(user && user.phoneNumber === account.phone, 'FIREBASE_PHONE_MISMATCH');
        Object.defineProperty(status, account.id, { value: user.disabled ? 'disabled' : 'active', enumerable: true });
      }
    }
  } finally { await deleteApp(app); }
  return status;
}
function checkRows(rows) {
  ensure(new Set(rows.map(r => r.id)).size === rows.length &&
    new Set(rows.map(r => r.phone)).size === rows.length, 'DUPLICATE_ACCOUNTS');
  for (const r of rows) {
    ensure(/^\+[1-9]\d{1,14}$/.test(r.phone), 'REVIEW_PHONE_NORMALIZATION');
    ensure(r.password_hash === null || /^\$2[aby]\$\d\d\$[./A-Za-z0-9]{53}$/.test(r.password_hash), 'REVIEW_AUTH_HASH');
  }
}
function tool(name, args, options = {}) {
  const result = spawnSync(postgresBin ? join(postgresBin, name + '.exe') : name, args,
    { windowsHide: true, maxBuffer: 512 * 1024 * 1024, ...options });
  // Utility diagnostics can include row data. Report the failing phase and exit status only.
  if (result.error || result.status !== 0) {
    const known = ['end of file', 'could not open', 'not a valid archive', 'unsupported version','timed out',
      'could not write', 'could not read', 'connection timeout', 'timeout expired','could not connect','server closed',
      'read-only transaction','invalid snapshot','terminating connection','permission denied', 'authentication failed'];
    const reason = known.find(s => result.stderr?.toString('utf8').toLowerCase().includes(s));
    const safeCode = /^[A-Z0-9_]+$/.test(result.error?.code ?? '') ? result.error.code : '';
    throw new Error([name, args.includes('--list') ? 'toc' : 'data', reason?.replaceAll(' ','_') || safeCode || 'failed'].join('_').toUpperCase());
  }
  return result.stdout;
}
async function exportAll() {
  stage = 'source_snapshot';
  const client = await openTarget(source);
  let rows;
  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    await client.query(utc);
    rows = await readAccounts(client);
    const snapshot = (await client.query('SELECT pg_export_snapshot() AS id')).rows[0].id;
    const accountBytes = Buffer.from(JSON.stringify({ source, rows }));
    if (!existsSync(join(dir, 'accounts.aead'))) encrypt('accounts.aead', accountBytes);
    ensure(decrypt('accounts.aead').equals(accountBytes), 'EXPORT_READBACK_MISMATCH');
    stage = 'rollback_archive';
    const dump = dumpSnapshot(source.database, snapshot, client.connection.stream.remoteAddress);
    encrypt('rollback.aead', dump);
    const restored = decrypt('rollback.aead');
    ensure(dump.equals(restored), 'ARCHIVE_READBACK_MISMATCH');
    await checkArchive(restored);
    encrypt('verified-archive.aead', Buffer.from(sanitizedManifest(restored)));
    await client.query('COMMIT');
    console.log(JSON.stringify({ source, exportedAccounts: rows.length, pendingDeletion: 0,
      profileImagesToReconnect: rows.filter(r => !!r.image_url).length, rollbackArchiveVerified: true }));
  } finally { await client.end(); }
  stage = 'firebase_verification';
  checkRows(rows);
  const statuses = await firebaseState(rows);
  encrypt('firebase.aead', Buffer.from(JSON.stringify(statuses)));
  console.log(JSON.stringify({ firebaseUidPhoneVerified: Object.keys(statuses).length,
    disabledAccounts: Object.values(statuses).filter(s => s === 'disabled').length }));
}
function dumpSnapshot(database, snapshot, address, extra = []) {
  const certFile = join(dir, 'tls-' + randomBytes(8).toString('hex') + '.pem');
  writeFileSync(certFile, rootCertificates.join('\n'), { flag: 'wx' });
  try {
    return tool('pg_dump', ['--no-password', '--format=custom', '--snapshot=' + snapshot, ...extra], { env: {
      ...process.env, PGHOST: direct.hostname, PGHOSTADDR:address, PGPORT: direct.port || '5432', PGUSER: decodeURIComponent(direct.username),
      PGPASSWORD: decodeURIComponent(direct.password), PGDATABASE: database, PGSSLMODE: 'verify-full', PGSSLROOTCERT: certFile,
      PGCONNECT_TIMEOUT: '15', PGOPTIONS: '-c default_transaction_read_only=on' } });
  } finally { unlinkSync(certFile); }
}
async function compareSchemaArchive(client) {
  const { rows: [r] } = await client.query(`SELECT pg_export_snapshot() snapshot,EXISTS(SELECT FROM pg_db_role_setting
    WHERE setdatabase=(SELECT oid FROM pg_database WHERE datname=current_database()) AND setrole=0 AND
    'default_transaction_read_only=on'=ANY(setconfig)) fenced`);
  ensure(r.fenced, 'WRITE_FENCE_MISSING');
  const archive = dumpSnapshot(source.database, r.snapshot, client.connection.stream.remoteAddress, ['--schema-only']);
  const args = ['--schema-only', '--restrict-key=Yalla5rogaV2SchemaComparison', '--file=-'];
  const ddl = await readArchive(archive, args);
  const original = await readArchive(decrypt('rollback.aead'), args);
  const name = 'retirement-schema.aead';
  if (!existsSync(join(dir, name))) encrypt(name, archive);
  ensure((await readArchive(decrypt(name), args)) === ddl, 'SCHEMA_ARCHIVE_READBACK_FAILED');
  ensure(ddl === original, 'RETIREMENT_SCHEMA_CHANGED');
  return Buffer.byteLength(ddl);
}
async function captureRetirementSchema() {
  const client = await openTarget(source);
  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    const schemaBytes = await compareSchemaArchive(client);
    await client.query('COMMIT');
    console.log(JSON.stringify({ currentSchemaCaptured:true, originalAndFinalDdlByteEqual:true, schemaBytes }));
  } finally { await client.end(); }
}
async function readArchive(dump, args, env = process.env) {
  const child = spawn(postgresBin ? join(postgresBin, 'pg_restore.exe') : 'pg_restore', args,
    { windowsHide: true, stdio: ['pipe','pipe','ignore'], env });
  const output = [];
  child.stdout.on('data', chunk => output.push(chunk));
  const closed = new Promise((resolve, reject) => {
    child.on('error', reject);
    child.on('close', code => code === 0 ? resolve() : reject(new Error('ARCHIVE_READER_FAILED')));
    // Listing finishes after the TOC, before reading the entire input.
    child.stdin.on('error', error => { if (error.code !== 'EPIPE' && error.code !== 'EOF') reject(error); });
  });
  child.stdin.end(dump);
  await closed;
  return Buffer.concat(output).toString('utf8');
}
async function checkArchive(dump) {
  const toc = await readArchive(dump, ['--list']);
  ensure(/TABLE DATA public users\s/.test(toc) && /TABLE DATA public _prisma_migrations\s/.test(toc), 'ROLLBACK_CONTENTS_INCOMPLETE');
  // Read every compressed data block, including table payloads; never print generated SQL.
  await readArchive(dump, ['--file=NUL']);
}
async function testRollback() {
  const dump = decrypt('rollback.aead');
  ensure(sanitizedManifest(dump) === decrypt('verified-archive.aead').toString(), 'ARCHIVE_DIGEST_MISMATCH');
  const port = Number(process.env.YALLA_V2_TEST_PORT);
  const password = process.env.YALLA_V2_TEST_PASSWORD;
  ensure(Number.isInteger(port) && port > 1024 && port < 65536 && password?.length >= 32, 'EXPECTED_PRIVATE_TEST_CLUSTER');
  const client = new Client({ host:'127.0.0.1', port, user:'postgres', database:'postgres', password, ssl:false,
    connectionTimeoutMillis:5000 });
  try {
    await client.connect();
    const { rows:[check] } = await client.query(`SELECT current_database()='postgres' AND current_user='postgres'
      AND inet_server_addr()='127.0.0.1'::inet AND current_setting('neon.project_id',true) IS NULL
      AND NOT EXISTS(SELECT FROM pg_class WHERE relnamespace='public'::regnamespace) AS isolated`);
    ensure(check.isolated, 'EXPECTED_EMPTY_LOCAL_TEST_CLUSTER');
    const env = { ...process.env, PGHOST:'127.0.0.1', PGPORT:String(port), PGUSER:'postgres', PGPASSWORD:password,
      PGDATABASE:'postgres', PGSSLMODE:'disable', PGCLIENTENCODING:'UTF8' };
    await readArchive(dump, ['--single-transaction','--exit-on-error','--no-owner','--no-acl','--no-password','--dbname=postgres'], env);
    await client.query('BEGIN READ ONLY');
    await client.query(utc);
    const { source: archiveSource, rows } = JSON.parse(decrypt('accounts.aead'));
    ensure(isDeepStrictEqual(archiveSource, source) && isDeepStrictEqual(rows, await readAccounts(client)), 'ROLLBACK_USERS_DIFFER');
    const { rows:[counts] } = await client.query(`SELECT
      (SELECT count(*)::int FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r') AS tables,
      (SELECT count(*)::int FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL) AS migrations,
      (SELECT count(*)::int FROM places) AS legacy_places`);
    if (action === 'CompareFenced') await compareFenced(client);
    await client.query('COMMIT');
    console.log(JSON.stringify({ ...counts, rollbackDataRestored: true, exactAccountRowsCompared: rows.length }));
  } finally { await client.end(); }
}
async function compareFenced(local) {
  const live = await openTarget(source);
  try {
    await live.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    await live.query(utc);
    const mode = (await live.query(`SELECT EXISTS(SELECT FROM pg_db_role_setting WHERE setdatabase=
      (SELECT oid FROM pg_database WHERE datname=current_database()) AND setrole=0 AND 'default_transaction_read_only=on'=ANY(setconfig)) AS fenced`)).rows[0];
    ensure(mode.fenced,'WRITE_FENCE_MISSING');
    const tablesSql = "SELECT relname FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r' ORDER BY relname COLLATE \"C\"";
    const [a,b] = await Promise.all([live.query(tablesSql), local.query(tablesSql)]);
    ensure(isDeepStrictEqual(a.rows,b.rows) && a.rows.length>0,'RECOVERY_TABLES_DIFFER');
    const tables=a.rows.map(r=>r.relname);
    ensure(tables.every(t=>/^[a-z_][a-z0-9_]*$/.test(t)),'UNEXPECTED_TABLE_IDENTIFIER');
    const digestSql=tables.map(t=>`SELECT '${t}' AS name,count(*)::int AS rows,
      encode(sha256(convert_to(coalesce(string_agg(h,'' ORDER BY h COLLATE "C"),''),'UTF8')),'hex') AS digest
      FROM (SELECT encode(sha256(convert_to(to_jsonb(x)::text,'UTF8')),'hex') h FROM public."${t}" x) q`).join(' UNION ALL ');
    const [fresh, restored]=await Promise.all([live.query(digestSql),local.query(digestSql)]);
    const byTable=new Map(restored.rows.map(r=>[r.name,r]));
    const differences=fresh.rows.filter(r=>!isDeepStrictEqual(r,byTable.get(r.name))).map(r=>r.name);
    if (differences.length) console.log('Changed source tables: '+differences.join(', '));
    ensure(!differences.length,'RECOVERY_ROWS_DIFFER');
    console.log(JSON.stringify({fullDataComparison:true,tables:tables.length,rows:fresh.rows.reduce((n,t)=>n+t.rows,0)}));
    // Compare actual PostgreSQL archive SQL, including owners and privileges.
    // Catalog deparsing on a scratch cluster can change expression text.
    const schemaBytes = await compareSchemaArchive(live);
    const result = { tables:tables.length, rows:fresh.rows.reduce((n,t)=>n+t.rows,0), schemaBytes,
      matchedEveryRow:true, matchedSchemaBytes:true, comparedAt:new Date().toISOString(),
      archive:sanitizedManifest(decrypt('rollback.aead')) };
    if (!existsSync(join(dir,'equivalent-retirement.aead'))) encrypt('equivalent-retirement.aead',Buffer.from(JSON.stringify(result)));
    console.log(JSON.stringify({ tables:result.tables, totalComparedRows:result.rows,
      schemaBytes, matchedEveryRow:true, matchedSchemaBytes:true }));
    await live.query('COMMIT');
  } finally {await live.end();}
}
function accountProjection(r, status) {
  return { id: r.id, name: r.name, phone: r.phone, password_hash: r.password_hash,
    created_at: r.created_at, updated_at: r.updated_at, default_transport_mode: r.default_transportation_mode,
    preferred_language: 'en', profile_media_id: null, default_country_id: null, status };
}
async function resetLegacyClone(rows) {
  // Only valid for a separately provisioned legacy clone in the dedicated V2 database.
  // The selected fresh installation does not need or invoke this path.
  const client = await openTarget(destination, true);
  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ');
    await client.query(utc);
    const { rows: [scope] } = await client.query(`SELECT
      to_regclass('public.geographical_entities') IS NOT NULL AND to_regclass('public.governorates') IS NULL AND
      NOT EXISTS(SELECT FROM pg_stat_activity WHERE datname=current_database() AND pid<>pg_backend_pid())
      AS isolated`);
    ensure(scope.isolated, 'EXPECTED_OFFLINE_LEGACY_CLONE');
    const { rows: [list] } = await client.query(`SELECT string_agg(format('public.%I',relname), ',' ORDER BY relname)
      AS names FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'`);
    await client.query('LOCK TABLE ' + list.names + ' IN SHARE MODE NOWAIT');
    ensure(isDeepStrictEqual(await readAccounts(client), rows), 'CLONE_ACCOUNTS_DIFFER');
    const snapshot = (await client.query('SELECT pg_export_snapshot() AS id')).rows[0].id;
    const archive = dumpSnapshot(destination.database, snapshot, client.connection.stream.remoteAddress);
    const archiveName = 'legacy-clone-' + randomBytes(8).toString('hex') + '.aead';
    encrypt(archiveName, archive);
    const saved = decrypt(archiveName);
    ensure(saved.equals(archive), 'CLONE_BACKUP_MISMATCH');
    await checkArchive(saved);
    await client.query("SET LOCAL yalla.v2_verified_clone_backup='complete'");
    await client.query(readFileSync(new URL('./01_reset_database.sql',import.meta.url),'utf8'));
    await client.query('COMMIT');
    console.log(JSON.stringify({ resetTarget: destination, accountCount: rows.length, cloneBackup: archiveName }));
  } catch (error) { await client.query('ROLLBACK').catch(() => {}); throw error; }
  finally { await client.end(); }
}
async function verifyOrRestore() {
  stage = 'private_archive_verification';
  const { source: manifestTarget, rows } = JSON.parse(decrypt('accounts.aead'));
  ensure(isDeepStrictEqual(source, manifestTarget), 'ARCHIVE_SOURCE_MISMATCH');
  checkRows(rows);
  const dump = decrypt('rollback.aead');
  ensure(sanitizedManifest(dump) === decrypt('verified-archive.aead').toString(), 'ARCHIVE_DIGEST_MISMATCH');
  await checkArchive(dump);
  stage = 'source_reverification';
  if (action === 'RestoreRetired') {
    const marker = JSON.parse(decrypt('retirement.aead'));
    ensure(isDeepStrictEqual(marker.destination,destination) && marker.baseline === baseline &&
      marker.accounts === sanitizedManifest(decrypt('accounts.aead')) &&
      marker.rollback === sanitizedManifest(dump), 'RETIRED_ARCHIVE_IDENTITY_MISMATCH');
    const v2 = await openTarget(destination);
    try {
      const {rows:[r]}=await v2.query('SELECT EXISTS(SELECT FROM pg_database WHERE datname=$1) AS source_present',[source.database]);
      ensure(!r.source_present,'SOURCE_STILL_PRESENT');
    } finally {await v2.end();}
  } else {
    const client = await openTarget(source);
    try {
      await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
      await client.query(utc);
      ensure(isDeepStrictEqual(rows, await readAccounts(client)), 'SOURCE_CHANGED_EXPORT_AGAIN');
      if (action === 'VerifyRetirement') {
        const {rows:[r]}=await client.query(`SELECT EXISTS(SELECT FROM pg_db_role_setting
          WHERE setdatabase=(SELECT oid FROM pg_database WHERE datname=current_database()) AND setrole=0 AND
          'default_transaction_read_only=on'=ANY(setconfig)) AS fenced`);
        ensure(r.fenced,'EXPECTED_RETIREMENT_WRITE_FENCE');
      }
      await client.query('COMMIT');
    } finally { await client.end(); }
  }
  stage = 'firebase_reverification';
  const currentStatus = await firebaseState(rows);
  if (action === 'ResumeExport' && !existsSync(join(dir, 'firebase.aead'))) {
    encrypt('firebase.aead', Buffer.from(JSON.stringify(currentStatus)));
  }
  const oldStatus = JSON.parse(decrypt('firebase.aead'));
  ensure(isDeepStrictEqual(oldStatus, currentStatus), 'FIREBASE_STATUS_CHANGED');
  if (action === 'ResetClone') {
    stage = 'isolated_legacy_clone_reset';
    await resetLegacyClone(rows);
    return;
  }
  if (action === 'Verify' || action === 'ResumeExport') {
    console.log(JSON.stringify({ accountArchiveVerified: true, rollbackArchiveVerified: true, count: rows.length,
      firebaseUidPhoneVerified: rows.length, disabledAccounts: Object.values(oldStatus).filter(s => s === 'disabled').length,
      profileImagesToReconnect: rows.filter(r => !!r.image_url).length }));
    return;
  }
  stage = 'isolated_destination_restore';
  const target = await openTarget(destination, true);
  try {
    await target.query('BEGIN ISOLATION LEVEL SERIALIZABLE');
    await target.query(utc);
    const migration = readFileSync(new URL('../backend/prisma/migrations/' + baseline + '/migration.sql',import.meta.url));
    const { rows: migrations } = await target.query('SELECT migration_name, checksum, finished_at, rolled_back_at FROM _prisma_migrations');
    ensure(migrations.length === 1 && migrations[0].migration_name === baseline &&
      migrations[0].checksum === sanitizedManifest(migration) &&
      migrations[0].finished_at && !migrations[0].rolled_back_at, 'TARGET_BASELINE_MISMATCH');
    await target.query('LOCK TABLE users IN ACCESS EXCLUSIVE MODE');
    const expected = rows.map(r => accountProjection(r, oldStatus[r.id]));
    const { rows: [count] } = await target.query('SELECT count(*)::int AS n FROM users');
    // A retry may verify an already committed identical restore. It cannot alter an existing account.
    if (count.n === 0) {
      for (const r of expected) {
        await target.query(`INSERT INTO users (id,name,phone,password_hash,created_at,updated_at,
          default_transport_mode,preferred_language,profile_media_id,default_country_id,status)
          VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)`, Object.values(r));
        await target.query('INSERT INTO user_notification_preferences(user_id,updated_at) VALUES($1,now()) ON CONFLICT(user_id) DO NOTHING', [r.id]);
        await target.query(`INSERT INTO user_location_privacy(user_id,default_visibility,automatic_routing_usage,
          authorization_revision,updated_at) VALUES($1,'approximate',false,gen_random_uuid(),now()) ON CONFLICT(user_id) DO NOTHING`, [r.id]);
      }
    }
    const restored = (await target.query('SELECT to_jsonb(u) AS account FROM users u ORDER BY id COLLATE "C"')).rows.map(x => x.account);
    ensure(isDeepStrictEqual(restored, expected), 'RESTORED_ACCOUNT_FIELDS_DIFFER');
    const { rows: [safe] } = await target.query(`SELECT
      (SELECT count(*)::int FROM user_notification_preferences WHERE NOT whatsapp_enabled AND whatsapp_consent_at IS NULL
        AND whatsapp_policy_version IS NULL AND NOT departure_reminders) AS notifications,
      (SELECT count(*)::int FROM user_location_privacy WHERE NOT automatic_routing_usage AND consent_at IS NULL
        AND consent_policy_version IS NULL AND authorization_revision IS NOT NULL) AS privacy,
      (SELECT count(*)::int FROM user_fcm_tokens) AS tokens,(SELECT count(*)::int FROM password_recoveries) AS recovery`);
    ensure(safe.notifications === rows.length && safe.privacy === rows.length && !safe.tokens && !safe.recovery,
      'UNSAFE_DEFAULTS_OR_LEGACY_STATE');
    await target.query('COMMIT');
    if (action === 'VerifyRetirement' && !existsSync(join(dir, 'retirement.aead'))) {
      encrypt('retirement.aead',Buffer.from(JSON.stringify({destination,baseline,
        accounts:sanitizedManifest(decrypt('accounts.aead')),rollback:sanitizedManifest(dump)})));
    }
    console.log(JSON.stringify({ target: destination, restoredAndCompared: rows.length,
      exactUidPhoneNameTimestampsHashes: true, freshConsentDefaults: true, reusedIdenticalRestore: count.n > 0 }));
  } catch (error) { await target.query('ROLLBACK').catch(() => {}); throw error; }
  finally { await target.end(); }
}

try {
  ensure(key.length === 32, 'INVALID_ARCHIVE_KEY');
  if (action === 'Export' || (action === 'ResumeExport' && !existsSync(join(dir,'rollback.aead')))) await exportAll();
  else if (action === 'CaptureRetirementSchema') {stage='fenced_schema_backup';await captureRetirementSchema();}
  else if (action === 'TestRollback' || action === 'CompareFenced') { stage = 'private_local_rollback_rehearsal'; await testRollback(); }
  else if (['ResumeExport','Restore','Verify','ResetClone','VerifyRetirement','RestoreRetired'].includes(action)) {
    if (action === 'ResumeExport' && !existsSync(join(dir, 'verified-archive.aead'))) {
      stage = 'resume_rollback_archive_verification';
      const dump = decrypt('rollback.aead');
      await checkArchive(dump);
      encrypt('verified-archive.aead', Buffer.from(sanitizedManifest(dump)));
    }
    await verifyOrRestore();
  }
  else throw new Error('UNKNOWN_ACTION');
} catch (error) {
  const safe = /^[A-Z0-9_]{2,50}$/.test(error.message) ? error.message :
    (/^[a-zA-Z0-9_/-]{2,50}$/.test(error.code || '') ? error.code : 'FAILED');
  console.error('Account preservation stopped at ' + stage + ' (' + safe + ').');
  process.exitCode = 1;
} finally { key.fill(0); }
