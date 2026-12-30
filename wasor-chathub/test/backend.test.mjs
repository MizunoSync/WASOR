import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {DatabaseSync} from 'node:sqlite';
const source=readFileSync(new URL('../src/worker.js',import.meta.url),'utf8').replace("import { DurableObject } from 'cloudflare:workers';","class DurableObject { constructor(ctx,env){this.ctx=ctx;this.env=env;} }");
const {Hub}=await import('data:text/javascript;base64,'+Buffer.from(source).toString('base64'));
const setup=()=>{
 const db=new DatabaseSync(':memory:');db.exec(readFileSync(new URL('../migrations/0001_init.sql',import.meta.url),'utf8'));
 db.exec("INSERT INTO users(user_id,username,role) VALUES(1,'Alice','member'),(2,'Bob','moderator')");
 db.exec(readFileSync(new URL('../migrations/0004_names.sql',import.meta.url),'utf8'));
db.exec(readFileSync(new URL('../migrations/0006_archive.sql',import.meta.url),'utf8'));
db.exec(readFileSync(new URL('../migrations/0007_public_profiles.sql',import.meta.url),'utf8'));
db.exec(readFileSync(new URL('../migrations/0008_message_protection.sql',import.meta.url),'utf8'));
db.exec(readFileSync(new URL('../migrations/0009_legacy_activity.sql',import.meta.url),'utf8'));
const d1={prepare(q){let params=[];const execute=()=>db.prepare(q);return {bind(...p){params=p;return this},first:async()=>execute().get(...params),all:async()=>({results:execute().all(...params)}),run:async()=>({meta:{changes:execute().run(...params).changes}})}} ,async batch(stmts){const out=[];for(const s of stmts)out.push(await s.run());return out}};
 const local=new DatabaseSync(':memory:');
 const sql={exec(q,...a){const st=local.prepare(q);if(/^\s*select/i.test(q)){return{toArray:()=>st.all(...a)}}st.run(...a);return{toArray:()=>[]}}};
 const env={DB:d1,ALLOW_UNMODERATED_TEST:'true'};
 const hub=new Hub({storage:{sql},getWebSockets:()=>[]},env);
 return {hub,db,local,env,a:{user_id:1,username:'Alice',role:'member'},b:{user_id:2,username:'Bob',role:'moderator'}};
};
test('roster delta, stable heartbeat, expiry',async()=>{
 const {hub,a,b,local}=setup();
 const first=await hub.rpc(a,{op:'roster'});assert.equal(first.online_count,1);
 await hub.rpc(a,{op:'heartbeat'});
 assert.equal(hub.version(),first.version);
 const next=await hub.rpc(b,{op:'roster',after:first.version});assert.equal(next.changes.length,1);assert.equal(next.changes[0].user.username,'Bob');
 local.exec('UPDATE leases SET expires=0 WHERE uid=1');const last=hub.roster(next.version);assert.equal(last.changes[0].user,null);assert.equal(last.online_count,1);
});
test('chat moderation, idempotency, history and server-side roles',async()=>{
 const {hub,a,b,db,env}=setup();
 env.ALLOW_UNMODERATED_TEST='false';await assert.rejects(()=>hub.rpc(a,{op:'send',room:'global',message:'Hello',nonce:'abc1234567890123'}),{status:503});
 env.ALLOW_UNMODERATED_TEST='true';
 const payload={op:'send',room:'global',message:'Hello',nonce:'abc1234567890123'};
 await hub.rpc(a,payload);await hub.rpc(a,payload);
 const chat=await hub.rpc(b,{op:'chat',room:'global'});assert.equal(chat.rows.length,1);assert.equal(chat.rows[0].username,'Alice');
 await assert.rejects(()=>hub.rpc({...a,role:'admin'},{op:'delete',id:chat.rows[0].id}),{status:403});
 await hub.rpc(b,{op:'delete',id:chat.rows[0].id});
 assert.equal((await hub.rpc(a,{op:'chat',room:'global'})).rows.length,0);
 assert.equal(db.prepare('SELECT COUNT(*) n FROM moderation_log').get().n,1);
});
test('directory pagination and consent',async()=>{
 const {hub,a,db}=setup();db.exec("UPDATE users SET consent=0 WHERE user_id=2");
 const p=await hub.rpc(a,{op:'directory'});assert.equal(p.users.length,1);assert.equal(p.users[0].username,'Alice');assert.equal(p.next,null);
});
test('token authentication, expiry and revocation',async()=>{
 const {hub,db}=setup();db.exec("INSERT INTO credentials VALUES('valid',1,unixepoch()+600,0),('expired',1,0,0),('revoked',1,unixepoch()+600,1)");
 assert.equal((await hub.auth('valid')).username,'Alice');
 await assert.rejects(()=>hub.auth('expired'),{status:401});
 await assert.rejects(()=>hub.auth('revoked'),{status:401});
});

test('AI moderation accepts explicit safe results only',async()=>{
 const {hub,env}=setup();
 env.ALLOW_UNMODERATED_TEST='false';
 env.AI={run:async()=>({response:'safe'})};
 await hub.moderate('Olá');
 for(const response of ['unsafe','unsafe\\nS1','',null]){
  env.AI.run=async()=>({response});
  await assert.rejects(hub.moderate('hello'),{status:403});
 }
 env.AI.run=async()=>{throw Error('offline')};
 await assert.rejects(hub.moderate('hello'),{status:503});
});

test('archive is separate, admin only, searchable and paginated',async()=>{
 const {hub,db,a,b}=setup();
 db.exec("INSERT INTO legacy_directory(username) VALUES ('A_B'),('AxB')");
 await assert.rejects(hub.rpc({...b,role:'admin'},{op:'legacy_directory'}),{status:403});
 db.exec("UPDATE users SET role='admin' WHERE user_id=1");
 assert.equal((await hub.rpc(a,{op:'legacy_directory',q:'a_'})).total,1);
 assert.equal((await hub.rpc(a,{op:'legacy_directory',page:1})).rows.length,0);
 assert.equal((await hub.rpc(a,{op:'directory'})).users.length,2);
});

test('activity is opt-in, validated, and scoped to authenticated sessions',async()=>{
 const {hub,a,b,db}=setup();
 db.exec(readFileSync(new URL('../migrations/0005_activity.sql',import.meta.url),'utf8'));
 const payload={op:'hello',executor:'Potassium',current_game:'Demo',user_id:2,job_id:'never-log'};
 await hub.rpc(a,payload);
 const visible=async()=> (await hub.rpc(b,{op:'roster'})).users.find(x=>x.user_id===1);
 assert.equal((await visible()).executor,null);
 const first=hub.version();
 await hub.rpc(a,{...payload,share_activity:'v1'});
 const live=await visible();
 assert.equal(live.current_game,'Demo');
 assert.equal(live.executor,'Potassium');
 assert.equal(live.job_id,undefined);
 assert.equal((await hub.rpc(b,{op:'directory',q:'Alice'})).users[0].current_game,'Demo');
 await hub.rpc(a,{...payload,share_activity:'v1',op:'heartbeat'});
 await hub.rpc(a,{...payload,share_activity:'v1',current_game:'Second'});
 const history=(await hub.rpc(b,{op:'history'})).rows.filter(r=>r.user_id===1);
 assert.deepEqual(history.map(r=>r.current_game),['Second','Demo',null]);
 assert.equal(history[0].executor,'Potassium');
 assert.ok(!JSON.stringify(history).includes('never-log'));
 await hub.rpc(a,{op:'heartbeat'});
 const delta=await hub.rpc(b,{op:'roster',after:first});
 assert.equal(delta.changes.length,1);
 assert.equal(delta.changes[0].user.current_game,null);
 assert.equal((await visible()).executor,null);
 await hub.rpc(a,{...payload,share_activity:'v1',executor:'Fake',current_game:'<b>bad</b>'});
 assert.equal((await visible()).current_game,null);
 assert.equal((await visible()).executor,null);
 assert.equal((await hub.rpc(b,{op:'history'})).rows.find(x=>x.user_id===1).current_game,'Second');
});

test('per-reader deletion permissions, protected authors and revocation',async()=>{
 const {hub,db,a,b}=setup();
 db.exec("INSERT INTO users(user_id,username,role) VALUES(3,'Owner','admin'),(4,'Device','member'); INSERT INTO protected_authors VALUES(4)");
 const owner={user_id:3,role:'admin'},device={user_id:4,role:'member'};
 for(const u of [a,owner,device,b])await hub.rpc(u,{op:'send',room:'global',message:'Hello',nonce:'abcdefghi1234567'});
 const read=async u=>(await hub.rpc(u,{op:'chat',room:'global'})).rows;
 const mod=await read(b),member=await read(a),admin=await read(owner);
 assert.deepEqual(mod.map(x=>x.can_delete),[true,false,false,true]);
 assert.ok(member.every(x=>!x.can_delete));
 assert.deepEqual(admin.map(x=>x.can_delete),[true,false,true,true]);
 const remove=(who,id)=>hub.rpc(who,{op:'delete',id,can_delete:true,role:'admin'});
 for(const who of [a,b,device])await assert.rejects(remove(who,2),{status:403});
 await assert.rejects(remove(b,3),{status:403});
 db.exec("UPDATE users SET role='member' WHERE user_id=2");
 await assert.rejects(remove(b,1),{status:403});
 assert.equal(db.prepare('SELECT COUNT(*) n FROM moderation_log').get().n,0);
 assert.equal(db.prepare("SELECT COUNT(*) n FROM messages WHERE deleted=0 AND message='Hello'").get().n,4);
 await remove(owner,1);
 await assert.rejects(remove(owner,1),{status:403});
 assert.equal(db.prepare('SELECT COUNT(*) n FROM moderation_log').get().n,1);
});

test('legacy activity: full statistics, place aliases, paging and access isolation',async()=>{
 const {hub,db,a,b}=setup();
 db.exec("UPDATE users SET role='admin' WHERE user_id=1");
 for(let i=0;i<55;i++){
  const name='Old_'+i;
  db.prepare('INSERT INTO legacy_directory(username) VALUES(?)').run(name);
  db.prepare('INSERT INTO legacy_activity VALUES(?,?,?,?,?)').run(name,i<20?'First':'Second',i%2?'Park':'Parque',7,'2026-07-01 12:00:00+00');
 }
 const cmd={op:'legacy_activity'};
 const page=await hub.rpc(a,cmd);
 assert.equal(page.total,55);assert.equal(page.rows.length,50);
 assert.equal(page.summary.game_count,1);assert.equal(page.summary.games[0].count,55);
 assert.equal(page.summary.executors[0].count,35);assert.equal(page.summary.months[0].count,55);
 assert.equal(page.rows[0].logged_at,'2026-07-01T12:00:00Z');
 assert.equal((await hub.rpc(a,{...cmd,page:1})).rows.length,5);
 assert.equal((await hub.rpc(a,{...cmd,q:'Parque'})).total,28);
 assert.equal((await hub.rpc(a,{...cmd,q:'Old_0'})).total,1);
 assert.equal((await hub.rpc(a,{...cmd,q:'%'})).total,0);
 await assert.rejects(hub.rpc({...b,role:'admin'},cmd),{status:403});
 db.exec("UPDATE users SET role='member' WHERE user_id=1");
 await assert.rejects(hub.rpc(a,cmd),{status:403});
});

test('public session invites require explicit sharing and stay out of history',async()=>{
 const {hub,a,b,db}=setup();
 db.exec(readFileSync(new URL('../migrations/0005_activity.sql',import.meta.url),'utf8'));
 const job_id='12345678-1234-1234-1234-123456789abc';
 const live={op:'hello',share_activity:'v1',current_game:'Demo',place_id:123,job_id};
 const join={op:'join_session',place_id:123,target:a.user_id};
 await hub.rpc(a,live);
 assert.equal((await hub.rpc(b,join)).available,false);
 const ready=await hub.rpc(a,{...live,allow_join:true});
 assert.equal(ready.user.join_place,123);
 assert.equal((await hub.rpc(b,join)).job_id,job_id);
 assert.equal((await hub.rpc(a,join)).available,false);
 assert.equal((await hub.rpc(b,{...join,place_id:777})).available,false);
 for(const op of ['history','roster','directory'])assert.ok(!JSON.stringify(await hub.rpc(b,{op})).includes(job_id));
 await hub.rpc(b,{op:'stop_join',job_id});
 assert.equal((await hub.rpc(b,join)).available,true);
 await hub.rpc(a,{op:'stop_join',job_id});
 assert.equal((await hub.rpc(b,join)).available,false);
 await hub.rpc(a,{...live,allow_join:true});
 hub.invites.get(1).until=0;
 assert.equal((await hub.rpc(b,join)).available,false);
 await hub.rpc(a,{...live,allow_join:true});
 await hub.rpc(a,{...live,allow_join:true,current_game:null});
 assert.equal((await hub.rpc(b,join)).available,false);
});

test('counter survives presence, chat, cache churn, restart, merges and consent changes',async()=>{
 const {hub,a,b,db,env}=setup();
 const prepare=env.DB.prepare;
 let scans=0;
 env.DB.prepare=q=>{
  if(q.includes('FROM public_members WHERE user_id>?'))scans++;
  assert.ok(!q.includes('COUNT(DISTINCT profile_id)'));
  return prepare(q);
 };
 const first=await Promise.all([hub.memberCount(),hub.memberCount(),hub.directory(-100,'')]);
 assert.deepEqual(first.slice(0,2),[2,2]);
 await hub.rpc(a,{op:'heartbeat'});
 await hub.rpc(b,{op:'heartbeat'});
 await hub.rpc(a,{op:'send',room:'global',message:'Hello',nonce:'abc1234567890123'});
 for(let i=0;i<300;i++)await hub.cached('test:'+i,10000,async()=>i);
 for(let i=0;i<2214;i++)assert.equal(await hub.memberCount(),2);
 const warm=new Hub(hub.ctx,env);
 assert.equal(await warm.memberCount(),2);
 assert.equal(scans,1);
 db.exec("INSERT INTO users(user_id,username,role) VALUES(-3,'Guest3','member')");
 hub.trackMember({user_id:-3,profile_id:-3,username:'Guest3',role:'member',last_seen:0});
 assert.equal(await hub.memberCount(),3);
 hub.trackMember({user_id:-3,profile_id:1,username:'Alice',role:'member',last_seen:Math.floor(Date.now()/1000)+1});
 assert.equal(await hub.memberCount(),2);
 assert.equal((await hub.directory(-100,'alice'))[0].user_id,-3);
 assert.equal(scans,1);
 db.exec('UPDATE users SET consent=0 WHERE user_id IN (-3,2)');
 hub.synced=0;
 assert.equal(await hub.memberCount(),1);
 assert.equal(scans,2);
});

test('room invalidation is scoped and stale reads cannot replace new results',async()=>{
 const {hub}=setup();
 let finish;
 const old=hub.cached('chat:global:0',10000,()=>new Promise(resolve=>{finish=resolve}));
 await hub.cached('legacy-activity-v1',10000,async()=>1);
 hub.invalidate('chat:global:');
 await hub.cached('chat:global:0',10000,async()=>2);
 finish(0);await old;
 assert.equal(await hub.cached('chat:global:0',10000,async()=>3),2);
 assert.equal(await hub.cached('legacy-activity-v1',10000,async()=>4),1);
});

test('message reads use indexed author lookups without full member scans',async()=>{
 const {hub,a,db,env}=setup();
 const prepare=env.DB.prepare;
 let checks=0;
 env.DB.prepare=q=>{
  if(q.startsWith('SELECT m.id,m.user_id')){
   const plan=db.prepare('EXPLAIN QUERY PLAN '+q).all(...Array(q.split('?').length-1).fill(1));
   assert.ok(!plan.some(x=>/SCAN |MATERIALIZE/.test(x.detail)),JSON.stringify(plan));
   checks++;
  }
  return prepare(q);
 };
 for(const after of [0,5])await hub.rpc(a,{op:'chat',room:'global',after});
 assert.equal(checks,2);
});
