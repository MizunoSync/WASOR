import { DurableObject } from 'cloudflare:workers';
const now=()=>Math.floor(Date.now()/1000);
const iso=t=>new Date(t*1000).toISOString().replace('.000Z','Z');
const json=(value,status=200)=>Response.json(value,{status,headers:{'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'}});
const fail=(status,message)=>Object.assign(new Error(message),{status});
const limit=(n,max=100)=>Math.max(0,Math.min(max,Number.isSafeInteger(Number(n))?Number(n):0));
const cursor=n=>limit(n,Number.MAX_SAFE_INTEGER);
const hex=async x=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(x))),b=>b.toString(16).padStart(2,'0')).join('');
const randomToken=()=>Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,'0')).join('');
const validToken=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const roomFor=async x=>x==='global'?'global':typeof x==='string'&&/^[A-Za-z0-9_-]{16,80}$/.test(x)?'room:'+await hex(x):(()=>{throw fail(400,'invalid room')})();
const executors=new Set(['Athena', 'Atomic', 'Celery', 'Codex', 'Delta', 'Electron', 'Fluxus', 'Isaeva', 'KRNL', 'Lucid', 'Lynx', 'Madium', 'Potassium', 'Real', 'SirHurt', 'Solara', 'SynapseZ', 'Velocity', 'Volcano', 'Volt', 'Wave', 'WeAreDevs', 'Xeno']);
function sharedDetails(d){
 if(d.share_activity!=='v1')return {};
 const game=d.current_game;
 const title=typeof game==='string'&&game.length<=160&&!/[\p{Cc}\p{Cf}<>]/u.test(game)&&!/^https?:/i.test(game)?game.trim():null;
 return {executor:executors.has(d.executor)?d.executor:null,current_game:title||null};
}
function historyEntry(row){
 let details={};
 if(row.event.startsWith('activity:')){
  try{details=sharedDetails(JSON.parse(row.event.slice(9)))}catch{}
 }
 return {...row,event:'participation',logged_at:iso(row.logged_at),executor:details.executor||null,current_game:details.current_game||null};
}
const profile=u=>({user_id:u.user_id,profile_id:u.profile_id??u.user_id,username:u.player_name||u.username,is_admin:u.role==='admin',is_sub_admin:u.role==='moderator',executor:u.executor||null,current_game:u.current_game||null,updated_at:iso(u.last_seen||0)});
const safeMessage=x=>typeof x==='string'&&x.length<=500&&x.trim().length>0&&!/[\p{Cc}\p{Cf}<>]/u.test(x)&&!/(https?:|www\.|discord\.gg|\b\d{7,}\b)/i.test(x);
export default {
 async fetch(req,env){
  const p=new URL(req.url).pathname;
  if(p==='/health'&&req.method==='GET')return json({ok:true,version:6,cache:'profiles-v1'});
  if(p!=='/rpc'&&p!=='/ws'&&p!=='/auth/enroll'&&p!=='/auth/refresh')return json({error:'not found'},404);
  if(p!=='/ws'&&req.method!=='POST')return json({error:'method'},405);
  if(p==='/ws'&&(req.method!=='GET'||req.headers.get('Upgrade')?.toLowerCase()!=='websocket'))return json({error:'upgrade required'},426);
  // Single coordinator; DB data remains private. No cross-origin credential access.
  return env.HUB.get(env.HUB.idFromName('wasor-v1')).fetch(req);
 }
};
export class Hub extends DurableObject {
 constructor(ctx,env){
  super(ctx,env);this.sql=ctx.storage.sql;this.buckets=new Map();this.pages=new Map();this.pendingProfiles=new Map();this.invites=new Map();
  this.sql.exec('CREATE TABLE IF NOT EXISTS leases (uid INTEGER PRIMARY KEY, profile TEXT NOT NULL, expires INTEGER NOT NULL)');
  this.sql.exec('CREATE TABLE IF NOT EXISTS changes (seq INTEGER PRIMARY KEY AUTOINCREMENT, uid INTEGER NOT NULL, profile TEXT)');
  this.sql.exec('CREATE TABLE IF NOT EXISTS throttles (k TEXT PRIMARY KEY, n INTEGER NOT NULL, expires INTEGER NOT NULL)');
  this.sql.exec('CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v INTEGER NOT NULL)');
  this.sql.exec("INSERT OR IGNORE INTO meta VALUES ('version',0)");
  this.sql.exec('CREATE TABLE IF NOT EXISTS counted_members(uid INTEGER PRIMARY KEY,pid INTEGER NOT NULL)');
  this.ids=new Map(this.rows('SELECT uid,pid FROM counted_members').map(x=>[x.uid,x.pid]));
  this.synced=this.rows("SELECT v FROM meta WHERE k='members_synced'")[0]?.v||0;
  for(const {uid} of this.rows("SELECT uid FROM leases WHERE json_extract(profile,'$.join_place') IS NOT NULL"))this.endInvite(uid);
 }
 rows(q,...a){return this.sql.exec(q,...a).toArray()}
 rate(key,max,seconds){
  const t=now();let b=this.buckets.get(key);
  if(!b||b.until<=t){b={n:0,until:t+seconds};this.buckets.set(key,b)}
  if(++b.n>max)throw fail(429,'rate limited');
  if(this.buckets.size>10000){for(const [k,v] of this.buckets)if(v.until<=t)this.buckets.delete(k);if(this.buckets.size>10000)throw fail(503,'busy')}
 }
 async authRequest(d,ip,path){
  if(!d||typeof d!=='object'||Array.isArray(d))throw fail(400,'invalid payload');
  const enroll=path==='/auth/enroll',t=now();
  if(enroll&&d.consent!==true)throw fail(403,'consent required');
  if(!validToken(d.request_id))throw fail(400,'request id required');
  if(!enroll&&!validToken(d.refresh_token))throw fail(401,'refresh required');
  const key=path+':'+await hex(ip)+':'+Math.floor(t/3600);
  this.sql.exec('INSERT INTO throttles VALUES(?,1,?) ON CONFLICT(k) DO UPDATE SET n=n+1',key,t+3600);
  if(this.rows('SELECT n FROM throttles WHERE k=?',key)[0].n>(enroll?5:60))throw fail(429,'rate limited');
  this.rate(path,enroll?40:500,60);
  if(this.ctx.storage.getAlarm && await this.ctx.storage.getAlarm()===null)await this.ctx.storage.setAlarm(Date.now()+3600000);
  // Stable response for a lost reply. Only hashes go to D1.
  this.sql.exec('CREATE TABLE IF NOT EXISTS signing (id INTEGER PRIMARY KEY, secret TEXT NOT NULL)');
  if(!this.rows('SELECT id FROM signing')[0])this.sql.exec('INSERT INTO signing VALUES(1,?)',randomToken());
  const enc=new TextEncoder(),secret=this.rows('SELECT secret FROM signing')[0].secret;
  const signer=await crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['sign']);
  const input=path+':'+d.request_id+':'+(enroll?'':d.refresh_token);
  const sign=async label=>Array.from(new Uint8Array(await crypto.subtle.sign('HMAC',signer,enc.encode(label+input))),b=>b.toString(16).padStart(2,'0')).join('');
  const access=await sign('access'),refresh=await sign('refresh');
  const ah=await hex(access),rh=await hex(refresh),old=await hex(enroll?d.request_id:d.refresh_token);
  const db=this.env.DB,stmt=(q,...args)=>db.prepare(q).bind(...args);
  const result=async()=>{
   const row=await stmt('SELECT u.user_id,u.username,s.expires_at,c.expires_at AS access_exp FROM guest_sessions s JOIN users u USING(user_id) JOIN credentials c ON c.token_hash=s.access_hash AND c.user_id=u.user_id WHERE s.refresh_hash=? AND s.access_hash=? AND s.expires_at>? AND c.revoked=0 AND u.consent=1',rh,ah,t).first();
   if(!row)throw fail(401,'session unavailable');
   return {request_id:await sign("next"),user_id:row.user_id,guest_name:row.username,access_token:access,refresh_token:refresh,access_expires_at:row.access_exp,refresh_expires_at:row.expires_at};
  };
  const ops=[];
  if(enroll){
   if(await stmt('SELECT 1 FROM guest_sessions WHERE enrollment=?',old).first())return result();
   const id=-parseInt((await sign('identity')).slice(0,12),16)-1;
   ops.push(stmt("INSERT INTO users(user_id,username,role,consent) VALUES(?,?,'member',1)",id,'Guest'+(-id)),
    stmt('INSERT INTO guest_sessions(user_id,enrollment,access_hash,refresh_hash,expires_at) VALUES(?,?,?,?,?)',id,old,ah,rh,t+7776000));
  }else{
   ops.push(stmt('UPDATE guest_sessions SET access_hash=?,refresh_hash=?,expires_at=? WHERE refresh_hash=? AND expires_at>? AND user_id IN (SELECT user_id FROM credentials WHERE token_hash=guest_sessions.access_hash AND revoked=0) AND EXISTS (SELECT 1 FROM users WHERE user_id=guest_sessions.user_id AND consent=1)',ah,rh,t+7776000,old,t),
    stmt('DELETE FROM credentials WHERE user_id=(SELECT user_id FROM guest_sessions WHERE access_hash=?) AND token_hash<>?',ah,ah));
  }
  ops.push(stmt('INSERT OR IGNORE INTO credentials(token_hash,user_id,expires_at) SELECT access_hash,user_id,? FROM guest_sessions WHERE access_hash=?',t+3600,ah));
  try{await db.batch(ops)}catch(e){
   if(!enroll||!String(e).includes('UNIQUE'))throw e;
  }
  const session=await result();
  if(enroll&&!this.ids.has(session.user_id))this.trackMember({user_id:session.user_id,profile_id:session.user_id,username:session.guest_name,role:'member',last_seen:0});
  return session;
 }
 async auth(hash){
  const t=now();
  const u=await this.env.DB.prepare('SELECT u.*,p.name AS player_name,COALESCE(a.roblox_id,u.user_id) AS profile_id,c.expires_at FROM credentials c JOIN users u USING(user_id) LEFT JOIN visible_names p USING(user_id) LEFT JOIN profile_sessions s ON s.user_id=u.user_id AND (u.user_id>0 OR p.name IS NOT NULL) LEFT JOIN public_profiles a ON a.roblox_id=s.roblox_id WHERE c.token_hash=? AND c.revoked=0 AND c.expires_at>? AND u.consent=1').bind(hash,t).first();
  if(!u)throw fail(401,'invalid or expired credentials');
  return u;
 }
 change(uid,p){
  this.sql.exec('INSERT INTO changes(uid,profile) VALUES(?,?)',uid,p?JSON.stringify(p):null);
  this.sql.exec("UPDATE meta SET v=last_insert_rowid() WHERE k='version'");
  this.sql.exec('DELETE FROM changes WHERE seq <= (SELECT v-5000 FROM meta WHERE k=\'version\')');
 }
 version(){return this.rows("SELECT v FROM meta WHERE k='version'")[0].v}
 endInvite(uid){
  this.invites.delete(uid);
  const row=this.rows('SELECT profile FROM leases WHERE uid=?',uid)[0];
  if(!row)return;
  const p=JSON.parse(row.profile);
  if(!p.join_place)return;
  delete p.join_place;
  this.sql.exec('UPDATE leases SET profile=? WHERE uid=?',JSON.stringify(p),uid);
  this.change(uid,p);
 }
 prune(){
  for(const [uid,invite] of this.invites)if(invite.until<=now())this.endInvite(uid);
  const expired=this.rows('SELECT uid FROM leases WHERE expires<=?',now());
  for(const {uid} of expired){this.invites.delete(uid);this.sql.exec('DELETE FROM leases WHERE uid=?',uid);this.change(uid,null)}
 }
 async touch(u,d={}){
  this.prune();const t=now(),old=this.rows('SELECT * FROM leases WHERE uid=?',u.user_id)[0],p=profile({...u,...sharedDetails(d)});
  // Stable roster fields; heartbeat does not generate a delta.
  p.updated_at=iso(t);
  const prior=old&&JSON.parse(old.profile);
  const invite=p.current_game&&d.allow_join===true&&Number.isSafeInteger(d.place_id)&&d.place_id>0&&
   typeof d.job_id==='string'&&/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(d.job_id);
  if(invite)p.join_place=d.place_id;
  const changed=prior?.join_place!==p.join_place||!prior||prior.profile_id!==p.profile_id||prior.username!==p.username||prior.is_admin!==p.is_admin||prior.is_sub_admin!==p.is_sub_admin||prior.current_game!==p.current_game||prior.executor!==p.executor;
  const sharing=!!(p.current_game||p.executor);
  if(changed&&sharing&&!(prior?.join_place&&!invite))this.rate('details:'+u.user_id,10,60);
  if(invite)this.invites.set(u.user_id,{place_id:d.place_id,job_id:d.job_id,until:t+160});
  else this.invites.delete(u.user_id);
  if(!old||old.expires<t+180||changed)this.sql.exec('INSERT INTO leases VALUES(?,?,?) ON CONFLICT(uid) DO UPDATE SET profile=excluded.profile,expires=excluded.expires',u.user_id,JSON.stringify(p),t+300);
  if(changed){
   this.change(u.user_id,p);
   const event=sharing?'activity:'+JSON.stringify({share_activity:'v1',executor:p.executor,current_game:p.current_game}):'participation';
   const cutoff=t-900;
   // Distinct shared activity records survive reconnects without logging each heartbeat.
   await this.env.DB.batch([
    this.env.DB.prepare("INSERT INTO user_history(user_id,event) SELECT user_id,? FROM users WHERE user_id=? AND (last_seen<? OR (?=1 AND COALESCE((SELECT event FROM user_history WHERE user_id=? ORDER BY id DESC LIMIT 1),'')<>?))").bind(event,u.user_id,cutoff,sharing?1:0,u.user_id,event),
    this.env.DB.prepare('UPDATE users SET last_seen=? WHERE user_id=?').bind(t,u.user_id)
   ]);
   this.invalidate('history:');
  }
  const oldRow=this.members?.get(u.user_id);
  if((!oldRow&&this.ids.get(u.user_id)!==p.profile_id)||changed||this.pendingRows||this.members&&(!oldRow||oldRow.profile_id!==p.profile_id||oldRow.username!==p.username||oldRow.role!==u.role)){
   this.trackMember({user_id:u.user_id,profile_id:p.profile_id,username:p.username,role:u.role,last_seen:changed?t:(u.last_seen||0)});
  }
  return p;
 }
 roster(after){
  this.prune();const v=this.version();
  const old=this.rows('SELECT MIN(seq) AS n FROM changes')[0].n;
  const count=this.rows("SELECT COUNT(DISTINCT COALESCE(json_extract(profile,'$.profile_id'),uid)) AS n FROM leases")[0].n;
  if(after===null||after>v||(old!==null&&after<old-1)){
   return {reset:true,version:v,online_count:count,users:this.rows('SELECT profile FROM leases ORDER BY uid').map(x=>JSON.parse(x.profile))};
  }
  return {reset:false,version:v,online_count:count,changes:this.rows('SELECT uid,profile FROM changes WHERE seq>? AND seq IN (SELECT MAX(seq) FROM changes WHERE seq>? GROUP BY uid) ORDER BY seq',after,after).map(x=>({user_id:x.uid,user:x.profile?JSON.parse(x.profile):null}))};
 }
 invalidate(...prefixes){
  for(const key of this.pages.keys())if(prefixes.some(p=>key.startsWith(p)))this.pages.delete(key);
 }
 async cached(key,ttl,fn){
  const hit=this.pages.get(key);
  if(hit&&hit.until>Date.now())return hit.value;
  // Share concurrent reads. An invalidated promise cannot repopulate the cache.
  if(!hit&&this.pages.size>=256)this.pages.delete(this.pages.keys().next().value);
  const entry={until:Infinity,value:Promise.resolve().then(fn)};
  this.pages.set(key,entry);
  try{
   const data=await entry.value;
   entry.until=Date.now()+ttl;
   return data;
  }catch(e){
   if(this.pages.get(key)===entry)this.pages.delete(key);
   throw e;
  }
 }
 // A derived UID -> profile index in the coordinator. Never used for auth or roles.
 trackMember(row){
  const {user_id:id,profile_id:pid}=row;
  if(this.pendingRows)this.pendingRows.set(id,row);
  if(this.members)this.members.set(id,row);
  if(this.ids.get(id)===pid)return;
  this.ids.set(id,pid);
  this.sql.exec('INSERT OR REPLACE INTO counted_members(uid,pid) VALUES(?,?)',id,pid);
  this.total=null;
 }
 async syncMembers(){
  if(this.syncing)return this.syncing;
  const pending=this.pendingRows=new Map();
  this.syncing=(async()=>{
   const rows=new Map();
   let after=Number.MIN_SAFE_INTEGER;
   for(;;){
    const batch=(await this.env.DB.prepare('SELECT user_id,profile_id,username,role,last_seen FROM public_members WHERE user_id>? ORDER BY user_id LIMIT 2000').bind(after).all()).results;
    for(const row of batch)rows.set(row.user_id,row);
    if(batch.length<2000)break;
    after=batch.at(-1).user_id;
   }
   // D1 I/O can yield to enrollments, name changes and presence updates.
   for(const [id,row] of pending)rows.set(id,row);
   this.pendingRows=null;
   this.members=rows;
   for(const row of rows.values())this.trackMember(row);
   for(const id of this.ids.keys())if(!rows.has(id)){
    this.ids.delete(id);
    this.sql.exec('DELETE FROM counted_members WHERE uid=?',id);
    this.total=null;
   }
   this.synced=now();
   this.sql.exec("INSERT OR REPLACE INTO meta(k,v) VALUES('members_synced',?)",this.synced);
  })();
  try{await this.syncing}finally{this.syncing=null;this.pendingRows=null}
 }
 async memberCount(){
  if(!this.synced||now()-this.synced>=10800)await this.syncMembers();
  return this.total??=new Set(this.ids.values()).size;
 }
 async directory(after,q){
  if(!this.members||now()-this.synced>=1800)await this.syncMembers();
  const best=new Map(),needle=q.toLowerCase();
  for(const row of this.members.values()){
   if(row.profile_id<=after)continue;
   const prev=best.get(row.profile_id);
   if(!prev||row.last_seen>prev.last_seen||(row.last_seen===prev.last_seen&&row.user_id<prev.user_id))best.set(row.profile_id,row);
  }
  return Array.from(best.values()).filter(row=>row.username.toLowerCase().includes(needle))
   .sort((a,b)=>a.profile_id-b.profile_id).slice(0,51);
 }
 async moderate(message){
  if(!safeMessage(message))throw fail(400,'message rejected');
  if(this.env.MODERATION_URL){
   const url=new URL(this.env.MODERATION_URL);
   if(url.protocol!=='https:'||!this.env.MODERATION_SECRET)throw fail(503,'moderation not configured');
   const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+this.env.MODERATION_SECRET},body:JSON.stringify({text:message}),signal:AbortSignal.timeout(5000)});
   if(!r.ok||(await r.json()).allow!==true)throw fail(403,'message rejected by moderation');
  }else if(this.env.AI){
   const day=Math.floor(now()/86400),key='moderation:'+day;
   this.sql.exec('INSERT INTO throttles VALUES(?,1,?) ON CONFLICT(k) DO UPDATE SET n=n+1',key,(day+1)*86400);
   this.sql.exec('DELETE FROM throttles WHERE expires<=?',now());
   if(this.rows('SELECT n FROM throttles WHERE k=?',key)[0].n>500)throw fail(429,'daily moderation limit');
   let result;
   try{
    result=await this.env.AI.run('@cf/meta/llama-guard-3-8b',{messages:[{role:'user',content:message}],max_tokens:16});
   }catch{throw fail(503,'moderation unavailable')}
   const verdict=result?.response;
   if(typeof verdict!=='string'||!/^safe$/i.test(verdict.trim()))throw fail(403,'message rejected by moderation');
  }else if(this.env.ALLOW_UNMODERATED_TEST!=='true')throw fail(503,'moderation not configured');
 }
 notify(room){
  for(const ws of this.ctx.getWebSockets()){
   const a=ws.deserializeAttachment();
   if(a?.room===room&&a.expires>now()&&a.checkedUntil>now())try{ws.send(JSON.stringify({event:'chat_changed'}))}catch{}
  }
 }
 // A public Roblox lookup confirms the ID/name pair only. It never authenticates a session.
 async linkPublicProfile(u,id,name){
  if(!Number.isSafeInteger(id)||id<1)throw fail(400,'invalid public id');
  const db=this.env.DB;
  const link=await db.prepare('SELECT roblox_id FROM profile_sessions WHERE user_id=?').bind(u.user_id).first();
  if(link&&link.roblox_id!==id)throw fail(409,'different player');
  const known=await db.prepare('SELECT username FROM public_profiles WHERE roblox_id=?').bind(id).first();
  if(!known||known.username!==name){
   this.rate('lookup:'+u.user_id,5,60);
   const match=await this.cached('roblox:'+id,60000,async()=>{
    for(const batch of [false,true]){
     const controller=new AbortController();
     const timeout=setTimeout(()=>controller.abort(),2000);
     try{
      const options=batch?{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({userIds:[id],excludeBannedUsers:false})}:{};
      const r=await fetch('https://users.roblox.com/v1/users'+(batch?'':'/'+id),{...options,redirect:'error',signal:controller.signal});
      if(r.status===404&&!batch)throw fail(409,'unknown profile');
      if(!r.ok)continue;
      const raw=await r.json(),data=batch?raw.data?.[0]:raw;
      if(data?.id===id&&typeof data.name==='string')return data.name;
     }catch(e){if(e.status===409)throw e}
     finally{clearTimeout(timeout)}
    }
    throw fail(503,'public profile lookup unavailable');
   });
   if(match!==name)throw fail(409,'public profile mismatch');
  }
  if(!link||known?.username!==name||u.player_name!==name){
   await db.batch([
    db.prepare('INSERT INTO public_profiles(roblox_id,username) VALUES(?,?) ON CONFLICT(roblox_id) DO UPDATE SET username=excluded.username').bind(id,name),
    db.prepare('INSERT OR IGNORE INTO profile_sessions(user_id,roblox_id) VALUES(?,?)').bind(u.user_id,id),
    db.prepare('INSERT INTO player_names(user_id,name) SELECT user_id,? FROM profile_sessions WHERE user_id=? AND roblox_id=? ON CONFLICT(user_id) DO UPDATE SET name=excluded.name').bind(name,u.user_id,id)
   ]);
   const saved=await db.prepare('SELECT roblox_id FROM profile_sessions WHERE user_id=?').bind(u.user_id).first();
   if(saved?.roblox_id!==id)throw fail(409,'different player');
   this.invalidate('chat:','history:');
   if(known&&known.username!==name&&this.members){
    for(const row of this.members.values())if(row.profile_id===id)this.trackMember({...row,username:name});
   }
  }
  u.profile_id=id;u.player_name=name;
 }
 async rpc(u,d,ws){
  this.rate('u:'+u.user_id,45,60);
  if(!d||typeof d!=='object'||Array.isArray(d))throw fail(400,'invalid payload');
  const op=d.op;
  const mayReadArchive=async()=>!!await this.env.DB.prepare("SELECT 1 FROM users u LEFT JOIN archive_readers r ON r.user_id=u.user_id WHERE u.user_id=? AND u.consent=1 AND (u.role='admin' OR r.user_id IS NOT NULL)").bind(u.user_id).first();
  if(op==='stop_join'){
   const current=this.invites.get(u.user_id);
   if(current&&current.job_id===d.job_id)this.endInvite(u.user_id);
   return {ok:true};
  }
  if(op==='join_session'){
   const target=this.invites.get(d.target);
   if(!target||target.until<=now()||u.user_id===d.target||target.place_id!==d.place_id)return {available:false};
   return {available:true,place_id:target.place_id,job_id:target.job_id};
  }
  if(op==='legacy_activity'){
   if(!await mayReadArchive())throw fail(403,'archive access required');
   this.rate('archive:'+u.user_id,30,60);
   const q=d.q??'',page=limit(d.page,10000),db=this.env.DB;
   if(typeof q!=='string'||q.length>80||/[\p{Cc}]/u.test(q))throw fail(400,'invalid search');
   const pattern='%'+q.trim().replace(/[!%_]/g,'!$&')+'%';
   const filter=q.trim()?" WHERE username LIKE ?1 ESCAPE '!' OR current_game LIKE ?1 ESCAPE '!' OR executor LIKE ?1 ESCAPE '!'":"";
   const args=filter?[pattern]:[];
   const summary=await this.cached('legacy-activity-v1',3600000,async()=>{
    const executors=(await db.prepare("SELECT MIN(executor) name,COUNT(*) count FROM legacy_activity GROUP BY TRIM(executor) COLLATE NOCASE ORDER BY count DESC,name").all()).results;
    const months=(await db.prepare("SELECT substr(last_seen,1,7) name,COUNT(*) count FROM legacy_activity GROUP BY 1 ORDER BY 1").all()).results;
    const games=(await db.prepare(`WITH titles AS (
     SELECT CASE WHEN place_id>0 THEN CAST(place_id AS TEXT) ELSE 'title:'||lower(trim(current_game)) END AS k,
      current_game AS name,COUNT(*) n FROM legacy_activity GROUP BY k,current_game
     ), ranked AS (SELECT name,SUM(n) OVER (PARTITION BY k) AS count,ROW_NUMBER() OVER (PARTITION BY k ORDER BY n DESC,name) AS rn FROM titles)
     SELECT name,count,COUNT(*) OVER () AS game_count FROM ranked WHERE rn=1 ORDER BY count DESC,name LIMIT 25`).all()).results;
    return {executors,games,months,total:executors.reduce((n,x)=>n+x.count,0),game_count:games[0]?.game_count||0};
   });
   const total=filter?(await this.cached('activity-count:'+pattern,600000,()=>db.prepare('SELECT COUNT(*) n FROM legacy_activity'+filter).bind(...args).first())).n:summary.total;
   const rows=(await this.cached('activity-page:'+page+':'+pattern,300000,()=>db.prepare('SELECT username,current_game,executor,place_id,last_seen FROM legacy_activity'+filter+' ORDER BY last_seen DESC,username LIMIT 50 OFFSET ?').bind(...args,page*50).all())).results;
   return {summary,rows:rows.map(({last_seen,...row})=>({...row,logged_at:last_seen.slice(0,19).replace(' ','T')+'Z'})),total,page};
  }
  if(op==='legacy_directory'){
   if(!await mayReadArchive())throw fail(403,'archive access required');
   this.rate('archive:'+u.user_id,30,60);
   const q=d.q??'',page=limit(d.page,10000);
   if(typeof q!=='string'||!/^[a-zA-Z0-9_]{0,32}$/.test(q))throw fail(400,'invalid search');
   const pattern='%'+q.replaceAll('_','!_')+'%';
   const total=await this.cached('legacy-total:'+pattern,300000,()=>this.env.DB.prepare("SELECT COUNT(*) n FROM legacy_directory WHERE username LIKE ? ESCAPE '!'").bind(pattern).first());
   const r=await this.cached('legacy-r:'+page+':'+pattern,300000,()=>this.env.DB.prepare("SELECT username,last_seen FROM legacy_directory WHERE username LIKE ? ESCAPE '!' ORDER BY username LIMIT 50 OFFSET ?").bind(pattern,page*50).all());
   return {rows:r.results,total:total.n,page};
  }
  const previousName=u.player_name;
  if(op==='hello')this.pendingProfiles.delete(u.user_id);
  if(op==='hello' && u.user_id<0 && d.hide_name===true){
   if(u.player_name){
    await this.env.DB.prepare('INSERT OR IGNORE INTO hidden_names(user_id) VALUES(?)').bind(u.user_id).run();
    this.invalidate('chat:','history:');
   }
   u.player_name=null;u.profile_id=u.user_id;
   this.trackMember({user_id:u.user_id,profile_id:u.user_id,username:u.username,role:u.role,last_seen:u.last_seen||0});
  }else if(op==='hello' && u.user_id<0 && d.player_name!==undefined){
   if(typeof d.player_name!=='string'||!/^[A-Za-z0-9_]{1,20}$/.test(d.player_name))throw fail(400,'invalid name');
   if(d.roblox_id!==undefined&&d.hide_name===false){
    try{await this.linkPublicProfile(u,d.roblox_id,d.player_name)}
    catch(e){
     if(e.status!==503||e.message!=='public profile lookup unavailable')throw e;
     // Keep the session independent until Roblox confirms the public pair.
     if(u.player_name&&u.player_name!==d.player_name)throw fail(409,'different player');
     if(this.pendingProfiles.size>=3000)this.pendingProfiles.delete(this.pendingProfiles.keys().next().value);
     this.pendingProfiles.set(u.user_id,{id:d.roblox_id,name:d.player_name,next:now()+120});
    }
   }
   if(!u.player_name){
    await this.env.DB.prepare('INSERT OR IGNORE INTO player_names(user_id,name) VALUES(?,?)').bind(u.user_id,d.player_name).run();
    u.player_name=(await this.env.DB.prepare('SELECT name FROM player_names WHERE user_id=?').bind(u.user_id).first()).name;
    this.invalidate('chat:','history:');
   }
   if(u.player_name!==d.player_name)throw fail(409,'different player');
   if(d.hide_name===false&&!previousName){
    await this.env.DB.prepare('DELETE FROM hidden_names WHERE user_id=?').bind(u.user_id).run();
    u.profile_id=(await this.env.DB.prepare("SELECT profile_id FROM public_members WHERE user_id=?").bind(u.user_id).first()).profile_id;
    this.invalidate('chat:','history:');
   }else if(d.hide_name!==false&&await this.env.DB.prepare('SELECT 1 FROM hidden_names WHERE user_id=?').bind(u.user_id).first())u.player_name=null;
  }
  if(op==='hello'||op==='heartbeat'||op==='roster'){
   const pending=this.pendingProfiles.get(u.user_id);
   if(pending&&pending.next<=now()&&pending.name===u.player_name){
    pending.next=now()+300;
    try{
     await this.linkPublicProfile(u,pending.id,pending.name);
     this.pendingProfiles.delete(u.user_id);
    }catch(e){if(e.status!==503)this.pendingProfiles.delete(u.user_id)}
   }
   const me=await this.touch(u,d);
   if(op==='roster'){
    const result=this.roster(d.after==null?null:cursor(d.after));
    result.total_count=await this.memberCount();
    return result;
   }
   return op==='hello'?{supports_join:true,user:me,profile_pending:this.pendingProfiles.has(u.user_id),archive_access:await mayReadArchive()}:{user:me};
  }
  if(op==='directory'){
   const after=Number.isSafeInteger(d.after)&&d.after!==0?d.after:Number.MIN_SAFE_INTEGER,q=String(d.q||'').slice(0,32).replace(/[%_\\]/g,'');
   const r={results:await this.directory(after,q)};
   const users=r.results.slice(0,50).map(profile);
   const live=new Map(this.rows('SELECT uid,profile FROM leases WHERE expires>? AND uid IN ('+(users.map(()=>'?').join(',')||'NULL')+')',now(),...users.map(x=>x.user_id)).map(x=>[x.uid,JSON.parse(x.profile)]));
   for(const user of users){const p=live.get(user.user_id);if(p){user.current_game=p.current_game;user.executor=p.executor}}
   return {users,next:r.results.length>50?users.at(-1).profile_id:null};
  }
  if(op==='history'){
   const before=cursor(d.before)||Number.MAX_SAFE_INTEGER;
   const r=await this.cached('history:'+before,30000,()=>this.env.DB.prepare('SELECT h.id,h.user_id,u.profile_id,u.username,h.logged_at,h.event,u.role FROM user_history h JOIN public_members u USING(user_id) WHERE h.id<? ORDER BY h.id DESC LIMIT 50').bind(before).all());
   return {rows:r.results.map(historyEntry),next:r.results.length===50?r.results.at(-1).id:null};
  }
  if(op==='chat'){
   const room=await roomFor(d.room),after=cursor(d.after);
   if(ws){const a=ws.deserializeAttachment();ws.serializeAttachment({...a,room})}
   const r=await this.cached('chat:'+room+':'+after,2000,()=>this.env.DB.prepare('SELECT m.id,m.user_id,COALESCE(a.username,p.name,u.username) username,u.role,m.message,m.created_at,m.deleted FROM messages m JOIN users u USING(user_id) LEFT JOIN visible_names p USING(user_id) LEFT JOIN profile_sessions s ON s.user_id=u.user_id AND u.consent=1 AND (u.user_id>0 OR p.name IS NOT NULL) LEFT JOIN public_profiles a ON a.roblox_id=s.roblox_id WHERE room=? AND '+(after?'m.id>? ORDER BY m.id ASC':'m.id>? ORDER BY m.id DESC')+' LIMIT 50').bind(room,after).all());
   // Recent deletion reconciliation independent of incremental cursor.
   const deleted=await this.cached('deleted:'+room,5000,()=>this.env.DB.prepare('SELECT id FROM messages WHERE room=? AND deleted=1 ORDER BY id DESC LIMIT 250').bind(room).all());
   // The page cache is shared. Resolve actions only for the authenticated reader.
   const allowed=new Set();
   if(['admin','moderator'].includes(u.role)&&r.results.length){
    const ids=r.results.map(x=>x.id);
    const permissions=await this.env.DB.prepare('SELECT message_id FROM message_delete_permissions WHERE actor=? AND message_id IN ('+ids.map(()=>'?').join(',')+')').bind(u.user_id,...ids).all();
    for(const row of permissions.results)allowed.add(row.message_id);
   }
   return {rows:r.results.filter(x=>!x.deleted).map(x=>({id:x.id,can_delete:allowed.has(x.id),user_id:x.user_id,role:x.role,username:x.username,message:x.message,created_at:iso(x.created_at)})),cursor:r.results.length?Math.max(...r.results.map(x=>x.id)):after,deleted:deleted.results.map(x=>x.id),more:after>0&&r.results.length===50};
  }
  if(op==='send'){
   this.rate('send:'+u.user_id,8,30);
   const t=now(), key='send:'+u.user_id;
   this.sql.exec('INSERT INTO throttles VALUES(?,1,?) ON CONFLICT(k) DO UPDATE SET n=CASE WHEN expires<=? THEN 1 ELSE n+1 END,expires=CASE WHEN expires<=? THEN excluded.expires ELSE expires END',key,t+30,t,t);
   if(this.rows('SELECT n FROM throttles WHERE k=?',key)[0].n>8)throw fail(429,'send rate limited');
   const room=await roomFor(d.room),message=typeof d.message==='string'?d.message.trim():'';
   if(typeof d.nonce!=='string'||! /^[a-zA-Z0-9-]{16,64}$/.test(d.nonce))throw fail(400,'invalid nonce');
   await this.moderate(message);
   await this.env.DB.prepare('INSERT OR IGNORE INTO messages(room,user_id,message,nonce) VALUES(?,?,?,?)').bind(room,u.user_id,message,d.nonce).run();
   this.invalidate('chat:'+room+':');this.notify(room);return {ok:true};
  }
  if(op==='delete'){
   const id=cursor(d.id),db=this.env.DB;
   const m=await db.prepare('SELECT room FROM message_delete_permissions WHERE actor=? AND message_id=?').bind(u.user_id,id).first();
   if(!m)throw fail(403,'forbidden');
   const [,update]=await db.batch([
    db.prepare('INSERT INTO moderation_log(actor,message_id) SELECT actor,message_id FROM message_delete_permissions WHERE actor=? AND message_id=?').bind(u.user_id,id),
    db.prepare("UPDATE messages SET deleted=1,message='' WHERE id=? AND EXISTS(SELECT 1 FROM message_delete_permissions WHERE actor=? AND message_id=?)").bind(id,u.user_id,id)
   ]);
   if(update.meta.changes!==1)throw fail(403,'forbidden');
   this.invalidate('chat:'+m.room+':','deleted:'+m.room);this.notify(m.room);return {ok:true};
  }
  throw fail(404,'unknown operation');
 }
 async fetch(req){
  try{
   const ip=req.headers.get('CF-Connecting-IP')||'local';
   if(new URL(req.url).pathname==='/ws'){
    this.rate('connect:'+ip,30,60);
    if(this.ctx.getWebSockets().length>=3000)throw fail(503,'capacity');
    const pair=new WebSocketPair();const [client,server]=Object.values(pair);
    this.ctx.acceptWebSocket(server);server.serializeAttachment({ip,deadline:now()+20});
    if((await this.ctx.storage.getAlarm()??Infinity)>Date.now()+30000)await this.ctx.storage.setAlarm(Date.now()+30000);
    return new Response(null,{status:101,webSocket:client});
   }
   this.rate('http:'+ip,300,60);
   const token=req.headers.get('Authorization')?.match(/^Bearer ([a-f0-9]{64})$/)?.[1];
   const path=new URL(req.url).pathname;
   if(path==='/rpc'&&!validToken(token))throw fail(401,'authentication required');
   if(Number(req.headers.get('Content-Length'))>8192)throw fail(413,'too large');
   const reader=req.body?.getReader();
   if(!reader)throw fail(400,'body required');
   const decoder=new TextDecoder();let data='',size=0;
   while(true){const part=await reader.read();if(part.done)break;size+=part.value.byteLength;if(size>8192){await reader.cancel();throw fail(413,'too large')}data+=decoder.decode(part.value,{stream:true})}
   data+=decoder.decode();
   let d;try{d=JSON.parse(data)}catch{throw fail(400,'invalid JSON')}
   if(path.startsWith('/auth/'))return json(await this.authRequest(d,ip,path));
   return json(await this.rpc(await this.auth(await hex(token)),d));
  }catch(e){return json({error:e.status?e.message:'internal error'},e.status||500)}
 }
 async webSocketMessage(ws,raw){
  let id;
  try{
   if(typeof raw!=='string'||raw.length>8192)throw fail(413,'too large');
   const d=JSON.parse(raw);id=d.id;let a=ws.deserializeAttachment();
   if(!a.hash){
    this.rate('auth:'+a.ip,30,60);
    if(d.op!=='auth'||!validToken(d.token)||a.deadline<now())throw fail(401,'authentication required');
    const hash=await hex(d.token),u=await this.auth(hash);
    a={hash,uid:u.user_id,expires:u.expires_at,checkedUntil:now()+180};ws.serializeAttachment(a);
    ws.send(JSON.stringify({id,data:{user:profile(u)}}));return;
   }
   this.rate('socket:'+a.uid,90,60);
   const u=await this.auth(a.hash);
   ws.serializeAttachment({...a,checkedUntil:now()+180,expires:u.expires_at});
   const data=await this.rpc(u,d,ws);ws.send(JSON.stringify({id,data}));
  }catch(e){
   try{ws.send(JSON.stringify({id,error:e.status?e.message:'request failed',status:e.status||500}));if(e.status===401)ws.close(1008,'unauthorized')}catch{}
  }
 }
 async alarm(){
  this.prune();
  this.sql.exec('DELETE FROM throttles WHERE expires<=?',now());
  for(const ws of this.ctx.getWebSockets()){
   const a=ws.deserializeAttachment();if(!a?.hash&&a?.deadline<now()||a?.expires&&a.expires<=now())try{ws.close(1008,'expired')}catch{}
  }
  if(this.ctx.getWebSockets().length)await this.ctx.storage.setAlarm(Date.now()+30000);
  else if(this.rows('SELECT 1 FROM throttles LIMIT 1').length)await this.ctx.storage.setAlarm(Date.now()+3600000);
 }
 webSocketClose(ws){try{ws.close(1000,'closed')}catch{}}
 webSocketError(ws){try{ws.close(1011,'error')}catch{}}
}
