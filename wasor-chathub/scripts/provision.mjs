// Offline credential generation. Never distribute the SQL or other members' tokens.
import {randomBytes,createHash} from 'node:crypto';
import {writeFileSync} from 'node:fs';
const [id,name,role='member']=process.argv.slice(2);
if(!/^[1-9]\d{0,14}$/.test(id||'')||! /^[A-Za-z0-9_]{3,20}$/.test(name||'')||!['member','moderator','admin'].includes(role)) throw Error('Usage: node scripts/provision.mjs USER_ID USERNAME [member|moderator|admin]');
const token=randomBytes(32).toString('hex');
const hash=createHash('sha256').update(token).digest('hex');
const file='provision-'+id+'.sql';
writeFileSync(file,`INSERT INTO users(user_id,username,role) VALUES(${id},'${name}','${role}') ON CONFLICT(user_id) DO UPDATE SET username=excluded.username,role=excluded.role,consent=1;\nINSERT INTO credentials(token_hash,user_id,expires_at) VALUES('${hash}',${id},unixepoch()+2592000);\n`,{flag:'wx',mode:0o600});
console.log('SQL:',file,'\nIndividual token (share privately once):',token);
