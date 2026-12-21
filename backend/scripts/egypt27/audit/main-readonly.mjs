// Operator-only smoke test. Never start jobs, send location history or log database errors.
import assert from 'node:assert/strict';
import {readEnvironment} from '../../../../scripts/environment.mjs';

async function run(){
 const env=readEnvironment('production');
 const url=new URL(env.DATABASE_URL);
 assert.equal(url.hostname.replace('-pooler.','.'),env.EXPECTED_DATABASE_HOST);
 assert(url.hostname.endsWith('.neon.tech') && process.env.CHECK_MAIN_READONLY==='1');
 url.hostname=env.EXPECTED_DATABASE_HOST;
 url.search='?sslmode=require&sslaccept=strict&connection_limit=1&connect_timeout=15';
 process.env.DATABASE_URL=process.env.DIRECT_URL=url.href;
 process.env.NODE_ENV='test';
 const {prisma}=await import('../../../src/config/database.ts');
 let server;
 try{
  await prisma.$executeRaw`SET default_transaction_read_only=on`;
  async function verify(){
    const [row]=await prisma.$queryRaw`SELECT current_setting('transaction_read_only') ro,pg_backend_pid() pid`;
    assert.equal(row.ro,'on');
    return row.pid;
  }
  const pid=await verify();
  const {default:app}=await import('../../../src/app.ts');
  const {swaggerSpec}=await import('../../../src/config/swagger.ts');
  const path='/api/places/compact';
  assert(swaggerSpec.paths[path].post && swaggerSpec.paths['/api/places/{id}'].get);
  server=app.listen(0,'127.0.0.1');
  await new Promise(resolve=>server.once('listening',resolve));
  const base='http://127.0.0.1:'+server.address().port;
  async function query(body){
    const r=await fetch(base+path,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body)});
    assert.equal(r.status,200);
    return (await r.json()).data;
  }
  for(const text of ['مطعم','coffee']){
    const q=await query({mode:'search',text,bounds:[24,21,24.001,21.001]});
    assert(q.rows.length>0 && q.rows.length<=160);
  }
  const nearby={mode:'nearby',center:[30.0444,31.2357],limit:50};
  const q=await query(nearby);
  assert(q.rows.length && q.rows.length<=50);
  const delta=await query({...nearby,cursor:q.cursor});
  assert(!delta.reset);
  const p=q.rows[0];
  const cell=await query({mode:'cells',cells:[[0,Math.floor(p.longitude*100),Math.floor(p.latitude*100)]]});
  assert(cell.pages[0].rows.length>0);
  const r=await fetch(base+'/api/places/'+p.id);
  assert.equal(r.status,200);
  const data=(await r.json()).data;
  assert(data.id===p.id && 'description_ar' in data && 'description_en' in data);
  assert.equal(await verify(),pid);
  console.log('Read-only production smoke passed: both searches, nearby, delta, viewport, detail and OpenAPI');
 } finally {server?.close();await prisma.$disconnect()}
}
run().catch(e=>{console.error('Smoke failed',String(e.code??'unknown').replace(/[^a-zA-Z0-9_]/g,''),e.stack?.split('\n').find(x=>x.includes('main-readonly.mjs'))?.split('mjs:').pop()?.slice(0,8));process.exitCode=1});
