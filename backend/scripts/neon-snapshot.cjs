// Run from Git root with PostgreSQL 18 client tools in PG_BIN.
const fs=require('node:fs'), path=require('node:path'), {spawnSync}=require('node:child_process');
const {Client}=require('pg'), {createHash}=require('node:crypto');
const read=f=>fs.readFileSync(f,'utf8');
const parsedEnv=require('node:util').parseEnv(read('.env.production'));
const url=new URL(parsedEnv.DATABASE_URL);
const host=url.hostname.replace('-pooler.','.');
const expectedHost=(process.env.EXPECTED_DATABASE_HOST||parsedEnv.EXPECTED_DATABASE_HOST||'').replace('-pooler.','.');
if(!expectedHost||host!==expectedHost||url.pathname!=='/yalla5roga_database_v2') throw Error('Unreviewed target');
const out=path.resolve('../../database-backups',new Date().toISOString().slice(0,19).replace(/:/g,'-'));
const env={...process.env,PGUSER:decodeURIComponent(url.username),PGPASSWORD:decodeURIComponent(url.password),PGHOST:host,PGPORT:'5432',PGDATABASE:url.pathname.slice(1),PGSSLMODE:'verify-full',PGSSLROOTCERT:path.join(out,'roots.pem'),PGCLIENTENCODING:'UTF8',PGCONNECT_TIMEOUT:'20',PGOPTIONS:'-c default_transaction_read_only=on'};
let phase='connect';
const c=new Client({host,user:env.PGUSER,password:env.PGPASSWORD,database:env.PGDATABASE,ssl:true,port:5432,connectionTimeoutMillis:20000});
function run(tool,args,input){
 phase=tool;
 const r=spawnSync(path.join(process.env.PG_BIN,tool),args,{env,input,encoding:'utf8',maxBuffer:32*1024*1024,windowsHide:true});
 if(r.status!==0){console.error(r.stderr?.match(/SSL error: [a-zA-Z ]+/)?.[0],r.error?.code,r.stderr?.match(/certificate verify failed|could not translate|timeout|permission denied|authentication failed|syntax error|does not exist|ambiguous|root certificate|SSL error|connection refused|invalid snapshot/ig));throw Error()}
 return r.stdout;
}
c.on('error', e=>console.error('Snapshot session closed',e.code));
async function main(){
 fs.mkdirSync(out,{mode:0o700});
 console.log(out);fs.writeFileSync(env.PGSSLROOTCERT,require('node:tls').rootCertificates.join('\n'));
 await c.connect();
 await c.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
 await c.query('SET LOCAL idle_in_transaction_session_timeout=0');
 const [meta]=(await c.query("select pg_export_snapshot() snapshot,current_database() db,version(),pg_database_size(current_database()) bytes,now() captured,postgis_full_version() spatial")).rows;
 const file=n=>path.join(out,n);
 const save=(n,v)=>fs.writeFileSync(file(n),JSON.stringify(v,null,2),{mode:0o600});
 save('source.json',meta);
 save('permissions.json',(await c.query("select current_user, (select json_agg(r) from (select rolname,rolsuper,rolcanlogin,rolinherit,rolbypassrls from pg_roles) r) roles,(select json_agg(g) from information_schema.table_privileges g where table_schema='public') grants,(select json_agg(array[relname,pg_get_userbyid(relowner),relacl::text]) from pg_class where relnamespace='public'::regnamespace) owners,(select json_agg(array[proname,proacl::text]) from pg_proc where pronamespace='public'::regnamespace) routines,datacl from pg_database where datname=current_database()")).rows);
 const sql="BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\nSET TRANSACTION SNAPSHOT '"+meta.snapshot+"';\n"+read('deploy/db/inventory.sql')+'\n'+read('deploy/db/records.sql')+'\nROLLBACK;\n';
 const [rawInventory,...rawRows]=run('psql',['-XqAt','-v','ON_ERROR_STOP=1'],sql).trim().split(/\r?\n/);
 const inventory=JSON.parse(rawInventory),rows=rawRows.map(s=>JSON.parse(s));
 if(!inventory.migrations||!rows.length||inventory.schemas.join()!=='public') throw Error();
 fs.writeFileSync(file('database-inventory.json'),rawInventory);fs.writeFileSync(file('row-counts.json'),'['+rawRows.join(',')+']');
 console.log(meta.bytes,rows.length,inventory.migrations.length);
 const full=file('yalla5roga-full.dump');
 run('pg_dump',['-w','--snapshot='+meta.snapshot,'-Fc','-f',full]);
 run('pg_restore',['-s','-f',file('yalla5roga-schema.sql'),full]);
 await c.query('ROLLBACK');
 const toc=run('pg_restore',['--list',full]);
 if(!toc.includes('TABLE DATA public _prisma_migrations')||fs.statSync(full).size<1024)throw Error();
 run('pg_restore',['--file',process.platform==='win32'?'NUL':'/dev/null',full]);
 const sum=fs.readdirSync(out).filter(n=>/\.(sql|dump|json)$/.test(n)).sort().map(n=>createHash('sha256').update(fs.readFileSync(file(n))).digest('hex')+'  '+n).join('\n')+'\n';
 fs.writeFileSync(file('checksum.sha256'),sum);
 console.log(fs.statSync(full).size,sum.split('\n').find(l=>l.endsWith('.dump')));
 fs.writeFileSync(file('backup-report.md'),'Verified archive listing and full decode. Snapshot '+meta.captured.toISOString()+' UTC. Restore verification separate.\n');
}
main().catch(e=>{console.error('FAILED',phase,e.code);process.exitCode=1}).finally(()=>c.end());
