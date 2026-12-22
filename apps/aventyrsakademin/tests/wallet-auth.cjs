'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict'),path=require('node:path');
const html=fs.readFileSync(path.join(__dirname,'..','spargris-konto.html'),'utf8');
const core=html.match(/<script id="wallet-auth-core">([\s\S]*?)<\/script>/)[1];
const ui=html.match(/<script id="wallet-auth-ui">([\s\S]*?)<\/script>/)[1];
new vm.Script(ui); const ctx={module:{exports:{}}};vm.runInNewContext(core,ctx);const {createAccountController,cleanCode}=ctx.module.exports;
const code='32a25d3b-8e02-4fad-9d26-e64800bc2732',p='child-profile',d='child-device';
const ok=data=>({data,error:null}),err=(message,code='42501')=>({data:null,error:{message,code}});
function mock(){let user=null,hasFamily=false,paired=false,revoked=false,anonCalls=0,logs=[],lost=false,failNetwork=false;
 const parent={id:'parent',is_anonymous:false},child={id:'child',is_anonymous:true};
 const auth={
 getSession:async()=>ok({session:user?{user}:null}),
 getUser:async()=>failNetwork?err('Failed to fetch','NETWORK'):ok({user}),
 signInWithPassword:async ({email,password})=>{logs.push('parent-login');if(!email||password!=='valid')return err('Invalid login credentials','auth');user=parent;return ok({user})},
 signInAnonymously:async args=>{anonCalls++;if(args?.options?.data?.aa_pairing_code!==code)return err('Invalid pairing','auth');user=child;return ok({user})},
 signOut:async opts=>{assert.equal(opts.scope,'local');user=null;return ok({})}};
 const rpc=async(name,args)=>{logs.push(name);switch(name){
 case 'aa_wallet_snapshot': if(user===parent){if(!hasFamily)return err('Family not found');return ok({role:'parent',profiles:[{id:p}],devices:paired?[{id:d,profile_id:p,revoked_at:revoked?'2026-12-22':null}]:[]})}
 if(user===child){if(!paired||revoked)return err('Device not paired');return ok({role:'child',profiles:[{id:p}],devices:[]})}return err('Authentication required');
 case 'aa_create_family':if(user!==parent)return err('Forbidden');hasFamily=true;return ok('family');
 case 'aa_new_pairing':return user===parent&&args.p_profile===p?ok({code,expires_at:'2026-12-22T13:00:00Z'}):err('Forbidden');
 case 'aa_pair_device':if(user!==child||args.p_code!==code||revoked)return err('Invalid pairing');paired=true;if(lost){lost=false;return err('Failed to fetch','NETWORK')}return ok(p);
 case 'aa_revoke_device':if(user!==parent||args.p_device!==d)return err('Forbidden');revoked=true;return ok(null);
 default:throw Error('Unexpected RPC '+name)}};
 return {client:{auth,rpc},get anonCalls(){return anonCalls},logs,setUser(x){user=x==='parent'?parent:x==='child'?child:null},setLost(){lost=true},setNetwork(v){failNetwork=v},setRevoked(){revoked=true}};
}
(async()=>{
 let n=0;const check=()=>n++;let m=mock(),a=createAccountController(m.client);
 assert.equal((await a.inspect()).role,'signed-out');check();
 assert.equal(cleanCode(' '+code.toUpperCase()+' '),code);check();
 await assert.rejects(a.pair('invalid'),/engångskoden/);assert.equal(m.anonCalls,0);check();
 await assert.rejects(a.createFamily(),/förälder/);check();
 await assert.rejects(a.signInParent('x@example.invalid','wrong'),e=>e.message==='Invalid login credentials');check();
 assert.equal((await a.signInParent('x@example.invalid','valid')).role,'parent-setup');check();
 await assert.rejects(a.pair(code),/Logga ut/);assert.equal(m.anonCalls,0);check();
 assert.equal((await a.createFamily()).role,'parent');assert.equal((await a.createFamily()).role,'parent');assert.equal(m.logs.filter(x=>x==='aa_create_family').length,1);check();
 await assert.rejects(a.invite('foreign-profile'),/hör inte/);check();
 assert.equal((await a.invite(p)).code,code);check();
 await assert.rejects(a.revoke('foreign-device'),/hör inte/);check();
 await assert.rejects(a.signInParent('x@example.invalid','valid'),/Logga ut/);check();
 assert.equal((await a.signOut()).role,'signed-out');check();
 const wrong='11111111-2222-3333-4444-555555555555';
 await assert.rejects(a.pair(wrong),e=>e.message==='Invalid pairing');assert.equal(m.anonCalls,1);assert.equal((await a.inspect()).role,'signed-out');check();
 const child=await a.pair(code);assert.equal(child.role,'child');assert.equal(child.snapshot.profiles[0].id,p);assert.equal(m.anonCalls,2);check();
 await assert.rejects(a.pair(code),/redan kopplad/);check();
 await assert.rejects(a.invite(p),/hör inte/);await assert.rejects(a.revoke(d),/hör inte/);check();
 m.setNetwork(true);await assert.rejects(a.inspect(),e=>e.message==='Failed to fetch');m.setNetwork(false);check();
 m.setUser('parent');assert.equal((await a.revoke(d)).role,'parent');m.setUser('child');assert.equal((await a.inspect()).role,'unpaired');check();
 await assert.rejects(a.pair(code),e=>e.message==='Invalid pairing');check();
 m=mock();a=createAccountController(m.client);m.setLost();await assert.rejects(a.pair(code),e=>e.message==='Failed to fetch');assert.equal((await a.inspect()).role,'child');assert.equal(m.anonCalls,1);check();
 assert(!html.includes('aventyrsakademin-block-v1'));assert(!html.includes('sb_secret_'));assert(html.includes('aventyrsakademin-wallet-auth-v1'));check();
 console.log('Wallet auth regression: '+n+' passed');
})().catch(e=>{console.error(e);process.exitCode=1;});
